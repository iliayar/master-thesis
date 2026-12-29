package fcj

import Spec._

// The same spelling is used in regenerated Cangjie and in edits replayed
// through the frontend. Binder domains must not be lifted to expression types.
private[fcj] object SpecSource {
  def typ(t: Type): String = t match {
    case IntType => "Int"
    case Int64Type => "Int64"
    case BoolType => "Bool"
    case StringType => "String"
    case UnitType => "Unit"
    case RefType => "Ref"
    case SeqType(element) => s"Seq<${typ(element)}>"
  }

  private def binder(b: Binder): String = s"${b.name}: ${typ(b.declared)}"
  def binders(bs: Vector[Binder]): String = bs.iterator.map(binder).mkString(", ")

  // Match spec_parser.cpp. Implication associates to the right; all other
  // infix operators associate to the left. Quantifiers consume a whole body.
  private def precedence(op: String): Int = op match {
    case "==>" => 1
    case "||" => 3
    case "&&" => 4
    case "=" | "==" | "!=" => 5
    case "<" | "<=" | ">" | ">=" => 6
    case "+" | "-" | "++" => 7
    case "*" | "/" | "%" => 8
  }

  private def expressions(es: Vector[Expr]): String = es.iterator.map(expr(_)).mkString(", ")

  def expr(e: Expr, minimum: Int = 0): String = {
    def group(level: Int, text: String): String = if (level < minimum) s"($text)" else text
    e match {
      case Ref(binding) => binding.name
      case Field(receiver, name, _, _) => s"${expr(receiver)}.$name"
      case Access(field) => s"acc(${expr(field)})"
      case Result(_) => "result"
      case PureCall(name, args, _) => s"$name(${expressions(args)})"
      case Number(value) => value.toString
      case Bool(value) => value.toString
      case Text(spelling) => spelling
      case UnitValue => "()"
      case Sequence(elements, _) => s"[${expressions(elements)}]"
      case Index(base, index, _) => s"${expr(base, 10)}[${expr(index)}]"
      case Update(base, index, value) => s"${expr(base, 10)}[${expr(index)} := ${expr(value)}]"
      case Old(value) => s"old(${expr(value)})"
      case Unary("| |", operand, _) => s"${expr(operand, 10)}.size"
      case Unary(op, operand, _) => group(9, op + expr(operand, 10))
      case Binary(op @ ("div" | "mod"), left, right, _) => s"$op(${expr(left)}, ${expr(right)})"
      case Binary(op, left, right, _) =>
        val p = precedence(op)
        val rightAssoc = op == "==>"
        val l = expr(left, if (rightAssoc) p + 1 else p)
        val r = expr(right, if (rightAssoc) p else p + 1)
        group(p, s"$l $op $r")
      case Quantified(kind, params, triggers, body) =>
        val patterns = triggers.iterator.map(ts => s"{${expressions(ts)}} ").mkString
        group(0, s"$kind ${binders(params)} :: $patterns${expr(body)}")
      case Conditional(test, yes, no) => s"if (${expr(test)}) { ${expr(yes)} } else { ${expr(no)} }"
    }
  }

  def pure(f: FormalCangjie.PureFunction, modifier: String = ""): String = {
    val contracts = f.annotations.iterator.map(a => s"${a.name}[${clause(a.tree)}]\n").mkString
    s"${contracts}${modifier}func ${f.name}(${binders(f.params)}): ${typ(f.returnType)} { ${expr(f.body)} }"
  }

  private def block(proof: Proof): String = s"{ ${steps(proof)} }"
  private def steps(proof: Proof): String = proof.statements.iterator.map {
    case Assert(value) => s"assert ${expr(value)}"
    case Assign(target, value) => s"${target.name} = ${expr(value)}"
    case Declare(binding, value) =>
      val keyword = if (binding.mutable) "var" else "let"
      s"$keyword ${binder(binding)} = ${expr(value)}"
    case Branch(test, yes, no) =>
      s"if (${expr(test)}) ${block(yes)}" + no.fold("")(p => s" else ${block(p)}")
    case Loop(test, body) => s"while (${expr(test)}) ${block(body)}"
  }.mkString("; ")

  def clause(tree: Clause): String = tree match {
    case e: Expr => expr(e)
    case Given(params) => binders(params)
    case Decreases(measures) => expressions(measures)
    case Witnesses(values) => values.iterator.map { case (b, e) => s"${b.name} = ${expr(e)}" }.mkString(", ")
    case Evidence(entries) =>
      val inputs = entries.collect { case Input(b, e) => s"${b.name} = ${expr(e)}" }
      val outputs = entries.collect { case Witness(b, alias) => s"${b.name} as ${alias.name}" }
      val givenArgs = if (inputs.isEmpty) "" else inputs.mkString("given ", ", ", "")
      val binds = if (outputs.isEmpty) "" else outputs.mkString("bind ", ", ", "")
      if (inputs.nonEmpty && outputs.nonEmpty) s"$givenArgs; $binds" else givenArgs + binds
    case p: Proof => steps(p)
  }
}
