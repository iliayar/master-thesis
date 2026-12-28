package fcj

import fastparse.{Index => _, _}
import fastparse.ScalaWhitespace._
import Spec._

object SpecParser {
  private val reserved = Set("true", "false", "forall", "exists", "unfolding", "in", "if", "else",
    "while", "let", "var", "assert", "fold", "unfold", "apply", "package", "inhale", "assume", "exhale")

  private def keyword[$: P](word: String): P[Unit] = P(word ~~ !CharIn("a-zA-Z0-9_"))
  private def id[$: P]: P[String] = P((CharIn("a-zA-Z_") ~~ CharsWhileIn("a-zA-Z0-9_", 0)).!)
    .filter(s => !reserved(s)).opaque("identifier")
  private def typ[$: P]: P[TypeName] = P(id.rep(1, sep = ".") ~ ("<" ~/ typ.rep(1, sep = ",") ~ ">").?)
    .map { case (path, args) => TypeName(path, args.getOrElse(Nil)) }
  private def binder[$: P]: P[Binder] = P(id ~ ":" ~/ typ).map(Binder.tupled)
  private def binders[$: P]: P[Seq[Binder]] = P(binder.rep(1, sep = ","))

  private def number[$: P]: P[Expr] = P((CharsWhileIn("0-9") ~~ ("_" ~~ CharsWhileIn("0-9")).repX).!)
    .map(s => Number(BigInt(s.replace("_", ""))))
  private def string[$: P]: P[Expr] = P(("\"" ~~ (CharsWhile(c => c != '"' && c != '\\' && c != '\n' && c != '\r') |
    ("\\" ~~ CharIn("nrt0\\\\\""))).repX ~~ "\"").!).map(Text.apply)
  private def quantified[$: P]: P[Expr] = P((keyword("forall") | keyword("exists")).! ~/ binders ~ "::" ~ expr)
    .map(Quantified.tupled)
  private def unfolding[$: P]: P[Expr] = P(keyword("unfolding") ~/ expr ~ keyword("in") ~ expr)
    .map(Unfolding.tupled)
  private def condition[$: P]: P[Expr] = P("(" ~/ expr ~ ")")
  private def conditional[$: P]: P[Expr] = P(keyword("if") ~/ condition ~ "{" ~ expr ~ "}" ~
    keyword("else") ~ "{" ~ expr ~ "}").map(Conditional.tupled)
  private def atom[$: P]: P[Expr] = P(
    quantified | unfolding | conditional | number | string |
    keyword("true").map(_ => Bool(true)) | keyword("false").map(_ => Bool(false)) |
    id.map(Name.apply) | ("(" ~/ expr.? ~ ")").map(_.getOrElse(UnitValue)) |
    ("[" ~/ expr.rep(sep = ",") ~ "]").map(Sequence.apply) |
    ("|" ~/ expr ~ "|").map(Unary("| |", _)))

  private def suffix[$: P]: P[Expr => Expr] = P(
    ("." ~/ id).map(field => (base: Expr) => Select(base, field)) |
    ("[" ~/ expr ~ "]").map(index => (base: Expr) => Index(base, index)) |
    ("(" ~/ expr.rep(sep = ",") ~ ")").map(args => (base: Expr) => Call(base, args)))
  private def postfix[$: P]: P[Expr] = P(atom ~ suffix.rep)
    .map { case (base, ops) => ops.foldLeft(base)((value, op) => op(value)) }
  private def unary[$: P]: P[Expr] = P((StringIn("!", "-", "+").! ~/ unary).map(Unary.tupled) | postfix)

  private def chain[$: P](operand: => P[Expr], operator: => P[Unit]): P[Expr] =
    P(operand ~ (operator.! ~/ operand).rep).map { case (left, rest) =>
      rest.foldLeft(left) { case (l, (op, r)) => Binary(op, l, r) }
    }
  private def product[$: P]: P[Expr] = chain(unary, StringIn("*", "/", "%"))
  private def sum[$: P]: P[Expr] = chain(product, !"--*" ~~ StringIn("++", "+", "-"))
  private def relation[$: P]: P[Expr] = chain(sum, StringIn("<=", ">=", "<", ">"))
  // Logical equality, Cangjie equality and implication are different tokens.
  private def equality[$: P]: P[Expr] = chain(relation, !"==>" ~~ StringIn("==", "!=", "="))
  private def conjunction[$: P]: P[Expr] = chain(equality, "&&")
  private def disjunction[$: P]: P[Expr] = chain(conjunction, "||")
  private def wand[$: P]: P[Expr] = P(disjunction ~ ("--*" ~/ wand).?)
    .map { case (l, r) => r.fold(l)(Binary("--*", l, _)) }
  private def expr[$: P]: P[Expr] = P(wand ~ ("==>" ~/ expr).?)
    .map { case (l, r) => r.fold(l)(Binary("==>", l, _)) }

  private def assignSign[$: P]: P[Unit] = P("=" ~~ !CharIn("=>"))
  private def input[$: P]: P[Input] = P(id ~ assignSign ~/ expr).map(Input.tupled)
  private def witness[$: P]: P[Witness] = P(id ~ keyword("as") ~/ id).map(Witness.tupled)
  private def witnesses[$: P]: P[Seq[Witness]] = P(keyword("bind") ~/ witness.rep(1, sep = ","))
  private def evidence[$: P]: P[Evidence] = P(
    (keyword("given") ~/ input.rep(1, sep = ",") ~ (";" ~/ witnesses).?)
      .map { case (values, names) => Evidence(values, names.getOrElse(Nil)) } |
    witnesses.map(Evidence(Nil, _)))

  private def declaration[$: P]: P[Stmt] = P((keyword("let") | keyword("var")).! ~/ id ~
    (":" ~/ typ).? ~ assignSign ~ expr).map { case (kind, name, tpe, value) => Declare(kind == "var", name, tpe, value) }
  private def action[$: P]: P[Stmt] = P((keyword("assert") | keyword("fold") | keyword("unfold") |
    keyword("apply")).! ~/ expr).map(Action.tupled)
  private def block[$: P]: P[Proof] = P("{" ~/ statement.rep(sep = ";") ~ ";".? ~ "}").map(Proof.apply)
  private def statement[$: P]: P[Stmt] = P(
    (keyword("if") ~/ condition ~ block ~ (keyword("else") ~/ block).?).map(Branch.tupled) |
    (keyword("while") ~/ condition ~ block).map(Loop.tupled) |
    (keyword("package") ~/ expr ~ block).map(Package.tupled) | declaration | action |
    (id ~ assignSign ~/ expr).map(Assign.tupled) |
    postfix.filter(_.isInstanceOf[Call]).map(call => Invoke(call.asInstanceOf[Call])))
  private def proof[$: P]: P[Proof] = P(statement.rep(1, sep = ";") ~ ";".?).map(Proof.apply)

  private def payload[$: P](name: String): P[Payload] = name match {
    case "Given" => binders.map(Given.apply)
    case "Decreases" => expr.rep(1, sep = ",").map(Decreases.apply)
    case "CallProof" => evidence
    case "Proof" => proof
    case "Requires" | "Ensures" | "Invariant" | "Assert" => expr
    case _ => throw new IllegalArgumentException(s"unknown macro @$name")
  }
  private def complete[$: P](name: String): P[Payload] = P(Start ~ payload(name) ~ End)

  def parse(name: String, source: String): Payload = fastparse.parse(source, complete(name)(_)) match {
    case Parsed.Success(tree, _) => tree
    case failure: Parsed.Failure =>
      throw new IllegalArgumentException(s"@$name payload: ${failure.trace().aggregateMsg}")
  }
}
