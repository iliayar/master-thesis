package fcj

import FormalCangjie._
import SpecSource.clause

object Cangjie {
  def render(program: Program, erase: Boolean = false): String = new Cangjie(program, erase).render()
}

// std.core cannot import formal: the macro runtime itself depends on std.core.
// Erase directly from the typed tree, retaining the very same executable calls.
private final class Cangjie(program: Program, erase: Boolean) {
  private val intrinsics = program.model.fold(Vector.empty[Intrinsic])(_.intrinsics)
  private def declaration(b: Binding): String = s"${b.name}: ${b.tpe}"

  // Preserve the tree even for x + (y - z): regrouping can change overflow.
  private def expression(expr: Expr, nested: Boolean = false): String = expr match {
    case Ref(binding) => binding.name
    case Integer(n) => n.toString
    case BooleanLit(b) => b.toString
    case UnitLit => "()"
    case Call(name, args, _, proof) =>
      val call = s"$name(${args.iterator.map(expression(_)).mkString(", ")})"
      if (erase) call else proof.fold(call)(a => s"@CallProof[${clause(a.tree)}]($call)")
    case IntrinsicCall(target, args, _) =>
      s"${intrinsics(target).name}(${args.iterator.map(expression(_)).mkString(", ")})"
    case Negate(value) => s"-(${expression(value)})"
    case Binary(op, left, right) =>
      val text = s"${expression(left, true)} ${op.symbol} ${expression(right, true)}"
      if (nested) s"($text)" else text
  }

  private def block(body: Block, indent: String, head: Vector[Annotation] = Vector.empty): String = {
    val inner = indent + "    "
    val code = new StringBuilder("{\n")
    if (!erase) head.foreach(a => code.append(s"$inner@${a.name}(${clause(a.tree)})\n"))
    def witnessLines(values: Vector[Annotation]): Unit =
      if (!erase) values.foreach(a => code.append(s"@Witness(${clause(a.tree)})\n$inner"))
    body.iterator.filterNot(stmt => erase && stmt.isInstanceOf[ProofStep]).foreach { stmt =>
      code.append(inner)
      stmt match {
        case Declare(binding, value) =>
          val keyword = if (binding.mutable) "var" else "let"
          code.append(s"$keyword ${declaration(binding)} = ${expression(value)}")
        case Assign(target, op, value) =>
          code.append(s"${expression(target)} ${op.fold("")(_.symbol)}= ${expression(value)}")
        case If(condition, yes, no, witnesses) =>
          witnessLines(witnesses)
          code.append(s"if (${expression(condition)}) ${block(yes, inner)}")
          if (no.nonEmpty) code.append(s" else ${block(no, inner)}")
        case While(condition, head, body) => code.append(s"while (${expression(condition)}) ${block(body, inner, head)}")
        case ProofStep(a) => code.append(s"@${a.name}(${clause(a.tree)})")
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

  def render(): String = {
    val pkg = program.model.fold("")(m => s"package ${m.pkg}\n\n")
    val imports = if (!erase && program.hasMacros) "import formal.*\n\n" else ""
    def modifier(visibility: String): String = if (visibility == "internal") "" else visibility + " "
    def contracts(as: Vector[Annotation]): String =
      if (erase) "" else as.iterator.map(a => s"@${a.name}[${clause(a.tree)}]\n").mkString
    // Erase the contract and declaration together: cjc reparses nested
    // declaration macros and cannot attach a contract to an empty expansion.
    val pure = if (erase) Iterator.empty else program.pure.iterator.map { f =>
      s"@Pure(${SpecSource.pure(f, modifier(f.visibility))})\n"
    }
    val functions = program.functions.iterator.map { f =>
      val params = f.params.map(declaration).mkString(", ")
      s"${contracts(f.annotations)}${modifier(f.visibility)}func ${f.name}($params): ${f.returnType} ${block(f.body, "")}\n"
    }
    pkg + imports + (pure ++ functions).mkString("\n")
  }
}
