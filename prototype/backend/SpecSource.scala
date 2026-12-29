package fcj

import Spec._

// The same spelling is used in regenerated Cangjie and in edits replayed
// through the frontend. Binder domains must not be lifted to expression types.
private[fcj] object SpecSource {
  def typ(t: Type): String = t match {
    case IntType => "Int"
    case Int64Type => "Int64"
    case BoolType => "Bool"
    case OrderingType => "Ordering"
    case StringType => "String"
    case UnitType => "Unit"
    case RefType => "Ref"
    case SeqType(element) => s"Seq<${typ(element)}>"
    case ElementType(name) => name
    case StateType(owner, name) => s"$owner.$name"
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
    def infix(op: String, left: Expr, right: Expr): String = {
      val p = precedence(op)
      val rightAssoc = op == "==>"
      val l = expr(left, if (rightAssoc) p + 1 else p)
      val r = expr(right, if (rightAssoc) p else p + 1)
      group(p, s"$l $op $r")
    }
    e match {
      case Ref(binding) => binding.name
      case Field(receiver, name, _, _) => s"${expr(receiver)}.$name"
      case Access(field) => s"acc(${expr(field)})"
      case Member(name, _) => s"this.$name"
      case Own(member) => s"acc(${expr(member)})"
      case PredicateCall(receiver, name, argument) => s"${expr(receiver)}.$name(${expr(argument)})"
      case Range(base, start, end) => s"${expr(base, 10)}[${expr(start)}..${expr(end)}]"
      case Result(_) => "result"
      case PureCall(name, args, _) => s"$name(${expressions(args)})"
      case Observe(state, name, argument, _) => s"${state.owner}.$name(${expr(argument)})"
      case BoundObserve(name, receiver, argument, _) => s"${expr(receiver, 10)}.$name(${expr(argument)})"
      case BoundMethod(name, receiver, argument, _) => s"${expr(receiver, 10)}.$name(${expr(argument)})"
      case OrderingValue(name) => s"Ordering.$name"
      case BoundCall(op, left, right, _) => infix(op.symbol, left, right)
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
      case Binary(op, left, right, _) => infix(op, left, right)
      case Quantified(kind, params, triggers, body) =>
        val patterns = triggers.iterator.map(ts => s"{${expressions(ts)}} ").mkString
        group(0, s"$kind ${binders(params)} :: $patterns${expr(body)}")
      case Conditional(test, yes, no) => s"if (${expr(test)}) { ${expr(yes)} } else { ${expr(no)} }"
    }
  }

  def signature(name: String, parameter: Option[String], bound: Option[FormalCangjie.Bound],
                params: String, result: String): String =
    parameter match {
      case Some(t) => s"func $name<$t>($params): $result where $t <: ${bound.get.name}<$t>"
      case None => s"func $name($params): $result"
    }

  def pure(f: FormalCangjie.PureFunction, bound: Option[FormalCangjie.Bound], modifier: String = ""): String = {
    val contracts = f.annotations.iterator.map(a => s"${a.name}[${clause(a.tree)}]\n").mkString
    val header = signature(f.name, f.typeParameter, bound, binders(f.params), typ(f.returnType))
    s"$contracts$modifier$header { ${expr(f.body)} }"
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
