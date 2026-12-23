package fcj

import FormalCangjie._

object Cangjie {
  private def operand(v: Value): String = v match {
    case slot: Slot => slot.name
    case Literal(n) => n.toString
  }

  private def function(f: Function): String = {
    val params = f.params.map(p => s"${p.name}: Int64").mkString(", ")
    val code = new StringBuilder(s"func ${f.name}($params): Int64 {\n")
    for (Step(target, op, left, right) <- f.steps) {
      val symbol = op match {
        case Add => "+"
        case Sub => "-"
      }
      code.append(s"    let ${target.name}: Int64 = ${operand(left)} $symbol ${operand(right)}\n")
    }
    code.append(s"    return ${operand(f.result)}\n}\n").result()
  }

  def render(program: Program): String = program.functions.map(function).mkString("\n")
}
