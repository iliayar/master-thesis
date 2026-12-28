package fcj

object FormalCangjie {
  sealed trait Type
  case object Int64 extends Type
  case object Bool extends Type

  final case class Binding(name: String, tpe: Type, mutable: Boolean)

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
  final case class If(condition: Expr, whenTrue: Block, whenFalse: Block) extends Stmt
  final case class While(condition: Expr, body: Block) extends Stmt
  final case class Return(value: Expr) extends Stmt

  final case class Function(name: String, params: Vector[Binding], returnType: Type, body: Block)
  final case class Program(functions: Vector[Function])
}
