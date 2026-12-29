package fcj

import FormalCangjie._
import SpecSource.clause

object Cangjie {
  def render(program: Program, erase: Boolean = false): String = new Cangjie(program, erase).render()
}

// Erase directly from the typed tree, retaining the very same executable calls.
private final class Cangjie(program: Program, erase: Boolean) {
  private val intrinsics = program.model.fold(Vector.empty[Intrinsic])(_.intrinsics)
  private val bound = program.model.flatMap(_.bound)
  private def declaration(b: Binding): String = s"${b.name}: ${b.tpe}"
  private def withProof(call: String, proof: Option[Annotation]): String =
    if (erase) call else proof.fold(call)(a => s"@CallProof[${clause(a.tree)}]($call)")

  // Preserve the tree even for x + (y - z): regrouping can change overflow.
  private def expression(expr: Expr, nested: Boolean = false): String = expr match {
    case Ref(binding) => binding.name
    case Integer(n) => n.toString
    case BooleanLit(b) => b.toString
    case UnitLit => "()"
    case Call(name, args, _, proof) =>
      withProof(s"$name(${args.iterator.map(expression(_)).mkString(", ")})", proof)
    case IntrinsicCall(target, args, _, proof) =>
      val callee = intrinsics(target)
      val call = callee.form match {
        case PackageFunction => s"${callee.name}(${args.iterator.map(expression(_)).mkString(", ")})"
        case Operator(op) => binary(op, args.head, args(1), nested)
        case Method => s"${expression(args.head, true)}.${callee.name}(${expression(args(1))})"
        case Property => s"${expression(args.head)}.${callee.name}"
        case IndexGet => s"${expression(args.head)}[${expression(args(1))}]"
        case IndexSet => s"${expression(args.head)}[${expression(args(1))}] = ${expression(args(2))}"
      }
      withProof(call, proof)
    case Negate(value) => s"-(${expression(value)})"
    case Binary(op, left, right) => binary(op, left, right, nested)
  }

  private def binary(op: Op, left: Expr, right: Expr, nested: Boolean): String = {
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
        case ProofStep(Annotation("Ghost", _, tree)) => code.append(s"@Ghost ${clause(tree)}")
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
    val pkg = program.model.fold("") { m =>
      val owner = m.clientPackage.getOrElse(m.pkg)
      val header = if (owner.isEmpty) "" else s"package $owner\n\n"
      header + m.clientPackage.fold("")(_ => s"import ${m.pkg}.${m.name}\n\n")
    }
    def modifier(visibility: String): String = if (visibility == "internal") "" else visibility + " "
    def contracts(as: Vector[Annotation]): String =
      if (erase) "" else as.iterator.map(a => s"@${a.name}[${clause(a.tree)}]\n").mkString
    // Erase the contract and declaration together: cjc reparses nested
    // declaration macros and cannot attach a contract to an empty expansion.
    val pure = if (erase) Iterator.empty else program.pure.iterator.map { f =>
      s"@Pure(${SpecSource.pure(f, bound, modifier(f.visibility))})\n"
    }
    val functions = program.functions.iterator.map { f =>
      val params = f.params.map(declaration).mkString(", ")
      val header = SpecSource.signature(f.name, f.typeParameter, bound, params, f.returnType.toString)
      s"${contracts(f.annotations)}${modifier(f.visibility)}$header ${block(f.body, "")}\n"
    }
    pkg + (pure ++ functions).mkString("\n")
  }
}
