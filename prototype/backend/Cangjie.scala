package fcj

import FormalCangjie._

object Cangjie {
  private def declaration(b: Binding): String = s"${b.name}: ${b.tpe}"

  // Preserve the tree even for x + (y - z): regrouping can change overflow.
  private def expression(expr: Expr, nested: Boolean = false): String = expr match {
    case Ref(binding) => binding.name
    case Integer(n) => n.toString
    case BooleanLit(b) => b.toString
    case Call(name, args, _, proof) =>
      val call = s"$name(${args.map(expression(_)).mkString(", ")})"
      proof.fold(call)(a => s"@CallProof[${a.source}]($call)")
    case Binary(op, left, right) =>
      val text = s"${expression(left, true)} ${op.symbol} ${expression(right, true)}"
      if (nested) s"($text)" else text
  }

  private def block(body: Block, indent: String, head: Vector[Annotation] = Vector.empty): String = {
    val inner = indent + "    "
    val code = new StringBuilder("{\n")
    head.foreach(a => code.append(s"$inner@${a.name}(${a.source})\n"))
    def witnessLines(values: Vector[Annotation]): Unit =
      values.foreach(a => code.append(s"@Witness(${a.source})\n$inner"))
    body.foreach { stmt =>
      code.append(inner)
      stmt match {
        case Declare(binding, value) =>
          val keyword = if (binding.mutable) "var" else "let"
          code.append(s"$keyword ${declaration(binding)} = ${expression(value)}")
        case Assign(target, value) => code.append(s"${expression(target)} = ${expression(value)}")
        case If(condition, yes, no, witnesses) =>
          witnessLines(witnesses)
          code.append(s"if (${expression(condition)}) ${block(yes, inner)}")
          if (no.nonEmpty) code.append(s" else ${block(no, inner)}")
        case While(condition, head, body) => code.append(s"while (${expression(condition)}) ${block(body, inner, head)}")
        case ProofStep(a) => code.append(s"@${a.name}(${a.source})")
        case Evaluate(call) => code.append(expression(call))
        case Return(value, explicit, witnesses) =>
          witnessLines(witnesses)
          if (explicit) code.append("return ")
          code.append(expression(value))
      }
      code.append('\n')
    }
    code.append(indent).append('}').result()
  }

  def render(program: Program): String = {
    val imports = if (program.hasMacros) "import formal.*\n\n" else ""
    def modifier(visibility: String): String = if (visibility == "internal") "" else visibility + " "
    def contracts(as: Vector[Annotation]): String =
      as.iterator.map(a => s"@${a.name}[${a.source}]\n").mkString
    // Erase the contract and declaration together: cjc reparses nested
    // declaration macros and cannot attach a contract to an empty expansion.
    val pure = program.pure.iterator.map { f =>
      val clauses = f.annotations.iterator.map(a => s"${a.name}[${a.source}]\n").mkString
      s"@Pure($clauses${modifier(f.visibility)}${f.source})\n"
    }
    val functions = program.functions.iterator.map { f =>
      val params = f.params.map(declaration).mkString(", ")
      s"${contracts(f.annotations)}${modifier(f.visibility)}func ${f.name}($params): ${f.returnType} ${block(f.body, "")}\n"
    }
    imports + (pure ++ functions).mkString("\n")
  }
}
