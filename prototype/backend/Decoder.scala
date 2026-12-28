package fcj

import FormalCangjie._
import spray.json._

object Decoder {
  private type Scope = Map[String, Binding]
  private val operators = Seq(Add, Sub, Lt, Le, Gt, Ge, Eq, Ne).map(op => op.symbol -> op).toMap

  private implicit class Fields(json: JsValue) {
    def field(key: String): JsValue = json.asJsObject.fields.getOrElse(key, deserializationError(s"missing $key"))
    def shape(keys: String*): Unit =
      require(json.asJsObject.fields.keySet == keys.toSet, s"expected fields ${keys.mkString(", ")}")
    def text(key: String): String = field(key) match {
      case JsString(s) => s
      case _ => deserializationError(s"expected string for $key")
    }
    def items: Vector[JsValue] = json match {
      case JsArray(xs) => xs
      case _ => deserializationError("expected array")
    }
    def name: String = {
      val n = text("name")
      require(n.matches("[a-zA-Z_][a-zA-Z_0-9]*") && n != "_", s"invalid name: $n")
      n
    }
    def tpe(key: String = "type"): Type = text(key) match {
      case "Int64" => Int64
      case "Bool" => Bool
      case other => deserializationError(s"unknown type: $other")
    }
  }

  private def expression(node: JsValue, scope: Scope): Expr = {
    val expr = node.text("kind") match {
      case "ref" =>
        node.shape("kind", "type", "name")
        Ref(scope.getOrElse(node.name, deserializationError(s"unbound name: ${node.name}")))
      case "literal" =>
        node.shape("kind", "type", "value")
        node.field("value") match {
          case JsNumber(n) if n.isValidLong => Integer(n.toLong)
          case JsBoolean(b) => BooleanLit(b)
          case _ => deserializationError("invalid literal")
        }
      case "binary" =>
        node.shape("kind", "type", "op", "left", "right")
        val op = operators.getOrElse(node.text("op"), deserializationError("unknown operator"))
        val left = expression(node.field("left"), scope)
        val right = expression(node.field("right"), scope)
        require(left.tpe == right.tpe && (op == Eq || op == Ne || left.tpe == Int64),
          s"invalid operands: ${left.tpe} ${op.symbol} ${right.tpe}")
        Binary(op, left, right)
      case kind => deserializationError(s"unknown expression: $kind")
    }
    require(expr.tpe == node.tpe(), s"expression type mismatch: expected ${expr.tpe}")
    expr
  }

  // A value-producing block must end in a return or an if whose arms both return.
  // No early returns: a returned value cannot be overwritten by later statements.
  private def block(json: JsValue, outer: Scope, result: Option[Type]): Block = {
    val nodes = json.items
    require(result.isEmpty || nodes.nonEmpty, "missing return value")
    var scope = outer
    var declared = Set.empty[String]
    nodes.indices.map { i =>
      val node = nodes(i)
      val expected = if (i == nodes.size - 1) result else None
      val kind = node.text("kind")
      require(expected.isEmpty || kind == "return" || kind == "if", "missing final return")
      def checked(key: String, tpe: Type): Expr = {
        val expr = expression(node.field(key), scope)
        require(expr.tpe == tpe, s"$kind: expected $tpe, got ${expr.tpe}")
        expr
      }
      kind match {
        case "let" | "var" =>
          node.shape("kind", "name", "type", "value")
          val binding = Binding(node.name, node.tpe(), kind == "var")
          require(!declared(binding.name), s"duplicate local ${binding.name}")
          val init = checked("value", binding.tpe)
          scope += binding.name -> binding
          declared += binding.name
          Declare(binding, init)
        case "assign" =>
          node.shape("kind", "target", "value")
          expression(node.field("target"), scope) match {
            case ref: Ref if ref.binding.mutable => Assign(ref, checked("value", ref.tpe))
            case _ => deserializationError("assignment requires a mutable local")
          }
        case "if" =>
          node.shape("kind", "condition", "then", "else")
          If(checked("condition", Bool), block(node.field("then"), scope, expected),
            block(node.field("else"), scope, expected))
        case "while" =>
          node.shape("kind", "condition", "body")
          While(checked("condition", Bool), block(node.field("body"), scope, None))
        case "return" =>
          node.shape("kind", "value")
          Return(checked("value", expected.getOrElse(deserializationError("unexpected return"))))
        case _ => deserializationError(s"unknown statement: $kind")
      }
    }.toVector
  }

  private def function(node: JsValue): Function = {
    node.shape("name", "params", "returnType", "body")
    val params = node.field("params").items.map { p =>
      p.shape("name", "type")
      Binding(p.name, p.tpe(), mutable = false)
    }
    val scope = params.map(p => p.name -> p).toMap
    require(scope.size == params.size, "duplicate parameter")
    val result = node.tpe("returnType")
    Function(node.name, params, result, block(node.field("body"), scope, Some(result)))
  }

  def decode(text: String): Program = {
    val root = text.parseJson
    root.shape("version", "functions")
    require(root.field("version") == JsNumber(2), "expected FormalCangjie v2")
    val functions = root.field("functions").items.map(function)
    require(functions.nonEmpty, "expected at least one function")
    require(functions.map(_.name).distinct.size == functions.size, "overloads are not supported")
    Program(functions)
  }
}
