package fcj

// Resolved by the frontend. References share their declaration's identity.
object Spec {
  sealed trait Type
  case object IntType extends Type
  case object Int64Type extends Type
  case object BoolType extends Type
  case object OrderingType extends Type
  val orderingCases = Vector("LT", "GT", "EQ")
  case object StringType extends Type
  case object UnitType extends Type
  case object RefType extends Type
  final case class SeqType(element: Type) extends Type
  final case class ElementType(name: String) extends Type
  final case class StateType(owner: String, name: String) extends Type
  private[fcj] def lifted(t: Type): Type = t match {
    case Int64Type => IntType
    case SeqType(element) => SeqType(lifted(element))
    case _ => t
  }
  final case class Binder(id: Int, name: String, declared: Type, mutable: Boolean = false) {
    val tpe: Type = lifted(declared)
  }

  sealed trait Clause
  final case class Given(params: Vector[Binder]) extends Clause
  final case class Decreases(measures: Vector[Expr]) extends Clause
  final case class Evidence(entries: Vector[Entry]) extends Clause
  final case class Witnesses(values: Vector[(Binder, Expr)]) extends Clause
  sealed trait Entry
  final case class Input(formal: Binder, value: Expr) extends Entry
  final case class Witness(output: Binder, alias: Binder) extends Entry

  sealed trait Expr extends Clause { def tpe: Type }
  final case class Ref(binding: Binder) extends Expr { def tpe: Type = binding.tpe }
  final case class Field(receiver: Expr, name: String, tpe: Type, declared: Type) extends Expr
  final case class Access(field: Field) extends Expr { def tpe: Type = BoolType }
  final case class Member(name: String, tpe: Type) extends Expr
  final case class Own(member: Member) extends Expr { def tpe: Type = BoolType }
  final case class PredicateCall(receiver: Expr, name: String, argument: Expr) extends Expr { def tpe: Type = BoolType }
  final case class Range(base: Expr, start: Expr, end: Expr) extends Expr { def tpe: Type = base.tpe }
  final case class Result(tpe: Type) extends Expr
  final case class PureCall(name: String, args: Vector[Expr], tpe: Type) extends Expr
  final case class Observe(state: StateType, name: String, argument: Expr, tpe: SeqType) extends Expr
  final case class BoundObserve(name: String, receiver: Expr, argument: Expr, tpe: Type) extends Expr
  final case class BoundCall(op: FormalCangjie.Op, left: Expr, right: Expr, tpe: Type) extends Expr
  final case class BoundMethod(name: String, receiver: Expr, argument: Expr, tpe: Type) extends Expr
  final case class OrderingValue(name: String) extends Expr { def tpe: Type = OrderingType }
  final case class Number(value: BigInt) extends Expr { def tpe: Type = IntType }
  final case class Bool(value: Boolean) extends Expr { def tpe: Type = BoolType }
  final case class Text(spelling: String) extends Expr { def tpe: Type = StringType }
  case object UnitValue extends Expr { def tpe: Type = UnitType }
  final case class Sequence(elements: Vector[Expr], tpe: SeqType) extends Expr
  final case class Index(base: Expr, index: Expr, tpe: Type) extends Expr
  final case class Update(base: Expr, index: Expr, value: Expr) extends Expr { def tpe: Type = base.tpe }
  final case class Old(value: Expr) extends Expr { def tpe: Type = value.tpe }
  final case class Unary(op: String, operand: Expr, tpe: Type) extends Expr
  final case class Binary(op: String, left: Expr, right: Expr, tpe: Type) extends Expr
  final case class Quantified(kind: String, params: Vector[Binder], triggers: Vector[Vector[Expr]], body: Expr) extends Expr {
    def tpe: Type = BoolType
  }
  final case class Conditional(condition: Expr, yes: Expr, no: Expr) extends Expr {
    def tpe: Type = yes.tpe
  }

  final case class Proof(statements: Vector[Stmt]) extends Clause
  sealed trait Stmt
  final case class Assert(value: Expr) extends Stmt
  final case class Assign(target: Binder, value: Expr) extends Stmt
  final case class Declare(binding: Binder, value: Expr) extends Stmt
  final case class Branch(condition: Expr, yes: Proof, no: Option[Proof]) extends Stmt
  final case class Loop(condition: Expr, body: Proof) extends Stmt
}
