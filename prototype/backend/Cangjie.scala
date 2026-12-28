package fcj

import FormalCangjie._

object Cangjie {
  private def declaration(b: Binding): String = s"${b.name}: ${b.tpe}"

  // Preserve the tree even for x + (y - z): regrouping can change overflow.
  private def expression(expr: Expr, nested: Boolean = false): String = expr match {
    case Ref(binding) => binding.name
    case Integer(n) => n.toString
    case BooleanLit(b) => b.toString
    case Binary(op, left, right) =>
      val text = s"${expression(left, true)} ${op.symbol} ${expression(right, true)}"
      if (nested) s"($text)" else text
  }

  private def block(body: Block, indent: String): String = {
    val inner = indent + "    "
    val code = new StringBuilder("{\n")
    body.foreach { stmt =>
      code.append(inner)
      stmt match {
        case Declare(binding, value) =>
          val keyword = if (binding.mutable) "var" else "let"
          code.append(s"$keyword ${declaration(binding)} = ${expression(value)}")
        case Assign(target, value) => code.append(s"${expression(target)} = ${expression(value)}")
        case If(condition, yes, no) =>
          code.append(s"if (${expression(condition)}) ${block(yes, inner)}")
          if (no.nonEmpty) code.append(s" else ${block(no, inner)}")
        case While(condition, body) => code.append(s"while (${expression(condition)}) ${block(body, inner)}")
        case Return(value) => code.append(s"return ${expression(value)}")
      }
      code.append('\n')
    }
    code.append(indent).append('}').result()
  }

  def render(program: Program): String = program.functions.map { f =>
    val params = f.params.map(declaration).mkString(", ")
    s"func ${f.name}($params): ${f.returnType} ${block(f.body, "")}\n"
  }.mkString("\n")
}
