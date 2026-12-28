package fcj

// Unresolved specification syntax. A name here need not be an executable
// binding, and integer literals are mathematical integers, not Int64 values.
object Spec {
  sealed trait Payload
  final case class TypeName(path: Seq[String], arguments: Seq[TypeName])
  final case class Binder(name: String, tpe: TypeName)
  final case class Given(params: Seq[Binder]) extends Payload
  final case class Decreases(measures: Seq[Expr]) extends Payload
  final case class Input(name: String, value: Expr)
  final case class Witness(name: String, alias: String)
  final case class Evidence(inputs: Seq[Input], witnesses: Seq[Witness]) extends Payload

  sealed trait Expr extends Payload
  final case class Name(value: String) extends Expr
  final case class Number(value: BigInt) extends Expr
  final case class Bool(value: Boolean) extends Expr
  final case class Text(spelling: String) extends Expr
  case object UnitValue extends Expr
  final case class Sequence(elements: Seq[Expr]) extends Expr
  final case class Select(base: Expr, field: String) extends Expr
  final case class Index(base: Expr, index: Expr) extends Expr
  final case class Call(callee: Expr, args: Seq[Expr]) extends Expr
  final case class Unary(op: String, operand: Expr) extends Expr
  final case class Binary(op: String, left: Expr, right: Expr) extends Expr
  final case class Quantified(kind: String, params: Seq[Binder], body: Expr) extends Expr
  final case class Unfolding(predicate: Expr, body: Expr) extends Expr
  final case class Conditional(condition: Expr, yes: Expr, no: Expr) extends Expr

  final case class Proof(statements: Seq[Stmt]) extends Payload
  sealed trait Stmt
  final case class Action(op: String, value: Expr) extends Stmt
  final case class Invoke(call: Call) extends Stmt
  final case class Assign(name: String, value: Expr) extends Stmt
  final case class Declare(mutable: Boolean, name: String, tpe: Option[TypeName], value: Expr) extends Stmt
  final case class Branch(condition: Expr, yes: Proof, no: Option[Proof]) extends Stmt
  final case class Loop(condition: Expr, body: Proof) extends Stmt
  final case class Package(wand: Expr, body: Proof) extends Stmt
}
