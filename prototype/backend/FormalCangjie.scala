package fcj

object FormalCangjie {
  sealed trait Type
  case object Int64 extends Type
  case object Bool extends Type
  case object UnitType extends Type { override def toString: String = "Unit" }
  final case class ModelType(spelling: String) extends Type { override def toString: String = spelling }

  final case class Binding(id: Int, name: String, tpe: Type, mutable: Boolean)
  final case class Annotation(name: String, agentSite: Option[String], tree: Spec.Clause)

  sealed abstract class Op(val symbol: String)
  sealed abstract class Arithmetic(symbol: String) extends Op(symbol)
  case object Add extends Arithmetic("+")
  case object Sub extends Arithmetic("-")
  case object Mul extends Arithmetic("*")
  case object Div extends Arithmetic("/")
  case object Mod extends Arithmetic("%")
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
  case object UnitLit extends Expr { def tpe: Type = UnitType }
  final case class Call(name: String, args: Vector[Expr], tpe: Type, proof: Option[Annotation]) extends Expr
  final case class IntrinsicCall(target: Int, args: Vector[Expr], tpe: Type) extends Expr
  final case class Negate(value: Expr) extends Expr { def tpe: Type = Int64 }
  final case class Binary(op: Op, left: Expr, right: Expr) extends Expr {
    def tpe: Type = op match {
      case _: Arithmetic => Int64
      case _ => Bool
    }
  }

  type Block = Vector[Stmt]
  sealed trait Stmt
  final case class Declare(binding: Binding, value: Expr) extends Stmt
  final case class Assign(target: Ref, op: Option[Arithmetic], value: Expr) extends Stmt
  final case class If(condition: Expr, whenTrue: Block, whenFalse: Block, witnesses: Vector[Annotation]) extends Stmt
  final case class While(condition: Expr, annotations: Vector[Annotation], body: Block) extends Stmt
  final case class ProofStep(annotation: Annotation) extends Stmt
  final case class Evaluate(call: Expr) extends Stmt
  final case class Return(value: Expr, explicit: Boolean, witnesses: Vector[Annotation]) extends Stmt

  final case class Function(name: String, visibility: String, params: Vector[Binding], returnType: Type,
                            annotations: Vector[Annotation], body: Block) {
    private def evidence(expr: Expr): Iterator[Annotation] = expr match {
      case Call(_, args, _, proof) => args.iterator.flatMap(evidence) ++ proof.iterator
      case IntrinsicCall(_, args, _) => args.iterator.flatMap(evidence)
      case Negate(value) => evidence(value)
      case Binary(_, l, r) => evidence(l) ++ evidence(r)
      case _: Integer | _: BooleanLit | _: Ref | UnitLit => Iterator.empty
    }
    private def steps(block: Block): Iterator[Annotation] = block.iterator.flatMap {
      case ProofStep(a) => Iterator.single(a)
      case Declare(_, init) => evidence(init)
      case Assign(_, _, value) => evidence(value)
      case Evaluate(call) => evidence(call)
      case Return(value, _, witnesses) => evidence(value) ++ witnesses.iterator
      case If(cond, yes, no, witnesses) => evidence(cond) ++ steps(yes) ++ steps(no) ++ witnesses.iterator
      case While(cond, head, body) => head.iterator ++ evidence(cond) ++ steps(body)
    }
    def allAnnotations: Iterator[Annotation] = annotations.iterator ++ steps(body)
  }
  final case class PureFunction(name: String, visibility: String, params: Vector[Spec.Binder], returnType: Spec.Type,
                                annotations: Vector[Annotation], body: Spec.Expr, agentSite: Option[String])
  final case class Intrinsic(name: String, params: Vector[Binding], returnType: Type, annotations: Vector[Annotation])
  final case class Model(pkg: String, name: String, tpe: ModelType, fields: Map[String, Spec.Type],
                         intrinsics: Vector[Intrinsic])
  final case class Program(pure: Vector[PureFunction], functions: Vector[Function], model: Option[Model]) {
    lazy val hasMacros: Boolean = pure.nonEmpty || functions.exists(_.allAnnotations.hasNext)
  }
}
