package fcj

object FormalCangjie {
  sealed trait Type
  case object Int64 extends Type
  case object Bool extends Type

  final case class Binding(id: Int, name: String, tpe: Type, mutable: Boolean)
  final case class Annotation(name: String, source: String, tree: Spec.Payload)

  sealed abstract class Op(val symbol: String)
  case object Add extends Op("+")
  case object Sub extends Op("-")
  case object Lt extends Op("<")
  case object Le extends Op("<=")
  case object Gt extends Op(">")
  case object Ge extends Op(">=")
  case object Eq extends Op("==")
  case object Ne extends Op("!=")

  sealed trait Expr { def tpe: Type }
  final case class Ref(binding: Binding) extends Expr { def tpe: Type = binding.tpe }
  final case class Integer(value: Long) extends Expr { def tpe: Type = Int64 }
  final case class BooleanLit(value: Boolean) extends Expr { def tpe: Type = Bool }
  final case class Call(name: String, args: Vector[Expr], tpe: Type, proof: Option[Annotation]) extends Expr
  final case class Binary(op: Op, left: Expr, right: Expr) extends Expr {
    def tpe: Type = op match {
      case Add | Sub => Int64
      case _ => Bool
    }
  }

  type Block = Vector[Stmt]
  sealed trait Stmt
  final case class Declare(binding: Binding, value: Expr) extends Stmt
  final case class Assign(target: Ref, value: Expr) extends Stmt
  final case class If(condition: Expr, whenTrue: Block, whenFalse: Block, witnesses: Vector[Annotation]) extends Stmt
  final case class While(condition: Expr, annotations: Vector[Annotation], body: Block) extends Stmt
  final case class ProofStep(annotation: Annotation) extends Stmt
  final case class Evaluate(call: Call) extends Stmt
  final case class Return(value: Expr, explicit: Boolean, witnesses: Vector[Annotation]) extends Stmt

  final case class Function(name: String, visibility: String, params: Vector[Binding], returnType: Type,
                            annotations: Vector[Annotation], body: Block)
  final case class PureFunction(name: String, visibility: String, params: Vector[Spec.Binder], returnType: Spec.Type,
                                annotations: Vector[Annotation], source: String, body: Spec.Expr)
  final case class Program(pure: Vector[PureFunction], functions: Vector[Function]) {
    private def annotated(expr: Expr): Boolean = expr match {
      case Call(_, args, _, proof) => proof.isDefined || args.exists(annotated)
      case Binary(_, l, r) => annotated(l) || annotated(r)
      case _: Integer | _: BooleanLit | _: Ref => false
    }
    private def hasProof(body: Block): Boolean = body.exists {
      case _: ProofStep => true
      case Declare(_, init) => annotated(init)
      case Assign(_, value) => annotated(value)
      case Evaluate(call) => annotated(call)
      case Return(value, _, witnesses) => witnesses.nonEmpty || annotated(value)
      case If(cond, yes, no, witnesses) => witnesses.nonEmpty || annotated(cond) || hasProof(yes) || hasProof(no)
      case While(cond, annotations, body) => annotations.nonEmpty || annotated(cond) || hasProof(body)
    }
    lazy val hasMacros: Boolean = pure.nonEmpty || functions.exists(f => f.annotations.nonEmpty || hasProof(f.body))
  }
}
