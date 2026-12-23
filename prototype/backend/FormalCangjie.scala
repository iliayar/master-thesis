package fcj

import spray.json._

// v1: straight-line code with checked Int64 arithmetic. The operands of a
// step may only name parameters and earlier results, never a future slot.
object FormalCangjie {
  sealed trait Value
  final case class Slot(index: Int) extends Value { def name: String = s"v$index" }
  final case class Literal(value: Long) extends Value

  sealed trait Op
  case object Add extends Op
  case object Sub extends Op
  final case class Step(target: Slot, op: Op, left: Value, right: Value)
  final case class Function(name: String, params: Vector[Slot], steps: Vector[Step], result: Value)
  final case class Program(functions: Vector[Function])

  // TODO: introduce explicit types and basic blocks before adding branches.
  private val slotName = "v(0|[1-9][0-9]*)".r
  private def value(json: JsValue, available: Int): Value = json match {
    case JsNumber(n) if n.isValidLong => Literal(n.toLong)
    case JsString(slotName(i)) if i.toInt < available => Slot(i.toInt)
    case _ => deserializationError(s"invalid or unbound Int64 operand: $json")
  }

  private def function(json: JsValue): Function = {
    val fields = json.asJsObject.fields
    require(fields.keySet == Set("name", "arity", "steps", "result"), "unknown function shape")
    val name = fields("name") match {
      case JsString(n) if n.matches("[a-zA-Z_][a-zA-Z_0-9]*") => n
      case _ => deserializationError("invalid function name")
    }
    val arity = fields("arity") match {
      case JsNumber(n) if n.isValidInt && n >= 0 => n.toInt
      case _ => deserializationError("invalid parameter count")
    }
    val steps = fields("steps") match {
      case JsArray(xs) => xs.zipWithIndex.map {
        case (JsArray(Vector(JsString(tag), lhs, rhs)), i) =>
          val op = tag match {
            case "add" => Add
            case "sub" => Sub
            case _ => deserializationError(s"unknown instruction: $tag")
          }
          val next = arity + i
          Step(Slot(next), op, value(lhs, next), value(rhs, next))
        case _ => deserializationError("invalid instruction")
      }
      case _ => deserializationError("expected instruction array")
    }
    Function(name, Vector.tabulate(arity)(Slot.apply), steps, value(fields("result"), arity + steps.size))
  }

  def decode(text: String): Program = {
    val fields = text.parseJson.asJsObject.fields
    require(fields.keySet == Set("version", "functions") && fields("version") == JsNumber(1),
      "expected FormalCangjie v1")
    val functions = fields("functions") match {
      case JsArray(xs) if xs.nonEmpty => xs.map(function)
      case _ => deserializationError("expected nonempty function array")
    }
    require(functions.map(_.name).distinct.size == functions.size, "overloads are not supported")
    Program(functions)
  }
}
