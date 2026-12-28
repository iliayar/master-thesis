package fcj

import FormalCangjie._
import spray.json._

object Decoder {
  private type Scope = Map[String, Binding]
  private type Signatures = Map[String, (Vector[Binding], Type)]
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

  private def annotations(node: JsValue, allowed: Set[String]): Vector[Annotation] =
    node.field("annotations").items.map { a =>
      a.shape("name", "payload")
      val name = a.name
      require(allowed(name), s"misplaced @$name")
      Annotation(name, a.text("payload"))
    }

  private def expression(node: JsValue, scope: Scope)(implicit signatures: Signatures): Expr = {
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
      case "call" =>
        node.shape("kind", "name", "args", "type", "annotations")
        val (params, result) = signatures.getOrElse(node.name, deserializationError(s"unknown function ${node.name}"))
        val args = node.field("args").items.map(expression(_, scope))
        require(args.map(_.tpe) == params.map(_.tpe), s"argument mismatch for ${node.name}")
        val evidence = annotations(node, Set("CallProof"))
        require(evidence.size <= 1, "duplicate call evidence")
        Call(node.name, args, result, evidence.headOption)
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

  // A trailing proof step must not displace a block's implicit value.
  private def block(json: JsValue, outer: Scope, result: Option[Type])(implicit signatures: Signatures): Block = {
    val nodes = json.items
    val lastExecutable = nodes.lastIndexWhere { node =>
      val kind = node.text("kind")
      kind != "assert" && kind != "proof"
    }
    require(result.isEmpty || lastExecutable >= 0, "missing return value")
    var scope = outer
    var declared = Set.empty[String]
    nodes.indices.map { i =>
      val node = nodes(i)
      val expected = if (i == lastExecutable) result else None
      val kind = node.text("kind")
      require(expected.isEmpty || kind == "return" || kind == "result" || kind == "if", "missing final return")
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
          node.shape("kind", "condition", "annotations", "body")
          While(checked("condition", Bool), annotations(node, Set("Invariant", "Decreases")),
            block(node.field("body"), scope, None))
        case "assert" | "proof" =>
          node.shape("kind", "payload")
          ProofStep(Annotation(if (kind == "assert") "Assert" else "Proof", node.text("payload")))
        case "evaluate" =>
          node.shape("kind", "value")
          expression(node.field("value"), scope) match {
            case call: Call => Evaluate(call)
            case _ => deserializationError("expected a call statement")
          }
        case "return" | "result" =>
          node.shape("kind", "value")
          require(kind != "return" || i == nodes.size - 1, "statement after explicit return")
          val tpe = expected.getOrElse(deserializationError("unexpected return"))
          Return(checked("value", tpe), explicit = kind == "return")
        case _ => deserializationError(s"unknown statement: $kind")
      }
    }.toVector
  }

  private def signature(node: JsValue): (Vector[Binding], Type) = {
    node.shape("name", "params", "returnType", "annotations", "body")
    val params = node.field("params").items.map { p =>
      p.shape("name", "type")
      Binding(p.name, p.tpe(), mutable = false)
    }
    (params, node.tpe("returnType"))
  }

  def decode(text: String): Program = {
    val root = text.parseJson
    root.shape("version", "functions")
    require(root.field("version") == JsNumber(3), "expected FormalCangjie v3")
    val nodes = root.field("functions").items
    require(nodes.nonEmpty, "expected at least one function")
    implicit val signatures: Signatures = nodes.iterator.map(n => n.name -> signature(n)).toMap
    require(signatures.size == nodes.size, "overloads are not supported")
    Program(nodes.map { node =>
      val (params, result) = signatures(node.name)
      val scope = params.iterator.map(p => p.name -> p).toMap
      require(scope.size == params.size, "duplicate parameter")
      try {
        Function(node.name, params, result, annotations(node, Set("Requires", "Ensures", "Given", "Decreases")),
          block(node.field("body"), scope, Some(result)))
      } catch {
        case e: IllegalArgumentException => throw new IllegalArgumentException(s"${node.name}: ${e.getMessage}", e)
      }
    })
  }
}
