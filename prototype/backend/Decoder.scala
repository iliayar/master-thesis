package fcj

import FormalCangjie._
import org.jgrapht.alg.connectivity.KosarajuStrongConnectivityInspector
import org.jgrapht.graph.{DefaultDirectedGraph, DefaultEdge}
import scala.jdk.CollectionConverters._
import spray.json._

object Decoder {
  private type Binders = Map[Int, Spec.Binder]
  private type Signatures = Map[String, Signature]
  private final case class Signature(params: Vector[Binding], result: Type, annotations: Vector[Annotation],
                                     scope: Scope, inputs: Binders, outputs: Binders)
  private val arithmetic = Seq[Arithmetic](Add, Sub, Mul, Div, Mod).map(op => op.symbol -> op).toMap
  private val operators = arithmetic ++ Seq(Lt, Le, Gt, Ge, Eq, Ne).map(op => op.symbol -> op)
  private val reserved = Set("true", "false", "forall", "exists", "unfolding", "in", "if", "else", "while",
    "let", "var", "assert", "fold", "unfold", "apply", "package", "inhale", "assume", "exhale", "old", "result")
  private val reservedFunctions = reserved ++ Set("acc", "perm", "div", "mod")
  private final case class PureSignature(params: Vector[Spec.Binder], result: Spec.Type)

  // Silver checks body recursion by decreases. Contracts and ranks must not
  // assume the function being justified, even through another function's body.
  private final class Resolution(val pure: Map[String, PureSignature], val model: Option[Model],
                                 val ids: collection.mutable.Set[Int]) {
    private lazy val graph = {
      val g = new DefaultDirectedGraph[String, DefaultEdge](classOf[DefaultEdge])
      pure.keysIterator.foreach(g.addVertex)
      g
    }
    private val contractEdges = collection.mutable.Set.empty[(String, String)]

    def dependency(from: String, to: String, body: Boolean): Unit = {
      graph.addEdge(from, to)
      if (!body) contractEdges += ((from, to))
    }

    def checkContracts(): Unit = if (contractEdges.nonEmpty) {
      val components = new KosarajuStrongConnectivityInspector(graph).stronglyConnectedSets()
      val component = components.asScala.iterator.zipWithIndex.flatMap { case (members, i) =>
        members.asScala.iterator.map(_ -> i)
      }.toMap
      contractEdges.foreach { case (from, to) =>
        require(component(from) != component(to), s"cyclic @Pure contract or measure: $from calls $to")
      }
    }
  }

  private implicit class Fields(json: JsValue) {
    def field(key: String): JsValue = json.asJsObject.fields.getOrElse(key, deserializationError(s"missing $key"))
    def shape(keys: String*): Unit = {
      val fields = json.asJsObject.fields
      keys.foreach(key => require(fields.contains(key), s"missing $key"))
      require(fields.size == keys.size, s"expected fields ${keys.mkString(", ")}")
    }
    // Ownership is for replay only. Decode and check both kinds identically.
    def annotationSite(tag: String): Option[String] = {
      if (json.asJsObject.fields.contains("agentSite")) {
        shape(tag, "tree", "agentSite")
        val key = text("agentSite")
        require(key.nonEmpty, "empty agent site")
        Some(key)
      } else {
        shape(tag, "tree")
        None
      }
    }
    def text(key: String): String = field(key) match {
      case JsString(s) => s
      case _ => deserializationError(s"expected string for $key")
    }
    def items: Vector[JsValue] = json match {
      case JsArray(xs) => xs
      case _ => deserializationError("expected array")
    }
    def id: Int = field("id") match {
      case JsNumber(n) if n.isValidInt && n > 0 => n.toInt
      case _ => deserializationError("expected a positive binding id")
    }
    def name: String = identifier("name")
    def visibility: String = text("visibility") match {
      case v @ ("public" | "protected" | "internal" | "private") => v
      case other => deserializationError(s"unknown function visibility: $other")
    }
    def identifier(key: String): String = {
      val n = text(key)
      require(n.matches("[a-zA-Z_][a-zA-Z_0-9]*") && n != "_", s"invalid name: $n")
      n
    }
    def tpe(key: String = "type", modelType: Option[ModelType] = None): Type = text(key) match {
      case "Int64" => Int64
      case "Bool" => Bool
      case "Unit" => UnitType
      case other => modelType.filter(_.spelling == other).getOrElse(deserializationError(s"unknown type: $other"))
    }

    def specType: Spec.Type = specTypeAt("type")
    def specTypeAt(key: String, declaration: Boolean = false): Spec.Type = {
      val tag = text(key)
      var depth = 0
      while (tag.startsWith("Seq<", 4 * depth)) depth += 1
      val end = tag.length - depth
      require(end > 4 * depth && tag.endsWith(">" * depth), s"invalid specification type: $tag")
      val base: Spec.Type = tag.substring(4 * depth, end) match {
        case "Int" => Spec.IntType
        case "Int64" if declaration || key == "type" && Set("binder", "let", "var")(text("kind")) => Spec.Int64Type
        case "Ref" => Spec.RefType
        case "Bool" => Spec.BoolType
        case "String" => Spec.StringType
        case "Unit" => Spec.UnitType
        case _ => deserializationError(s"unknown specification type: $tag")
      }
      (0 until depth).foldLeft(base)((element, _) => Spec.SeqType(element))
    }

    // Empty child lists are omitted, not encoded as null or [].
    def parts(min: Int, max: Int, keys: String*): Vector[JsValue] = {
      val children = json.asJsObject.fields.get("children") match {
        case None =>
          shape(("kind" +: keys): _*)
          Vector.empty
        case Some(xs) =>
          shape(("kind" +: "children" +: keys): _*)
          val values = xs.items
          require(values.nonEmpty, "empty children array")
          values
      }
      require(children.size >= min && children.size <= max, s"invalid child count for ${text("kind")}")
      children
    }

    def reference(bindings: Binders, tpe: Spec.Type): Spec.Binder = {
      val key = id
      val binding = bindings.getOrElse(key, deserializationError(s"unknown binding id $key"))
      require(binding.name == text("value") && binding.tpe == tpe, s"binding mismatch for id $key")
      binding
    }
  }

  private def lifted(tpe: Type): Spec.Type = tpe match {
    case Int64 => Spec.IntType
    case Bool => Spec.BoolType
    case UnitType => Spec.UnitType
    case _: ModelType => Spec.RefType
  }

  private def readBinder(node: JsValue, pure: Boolean): Spec.Binder = {
    node.shape("kind", "value", "type", "id")
    require(node.text("kind") == "binder", "expected binder")
    val b = Spec.Binder(node.id, node.identifier("value"), node.specType)
    require(!reserved(b.name), s"reserved binding '${b.name}'")
    require(!pure || b.tpe == b.declared, "@Pure binders must use normalized types")
    b
  }

  // IDs are unique program-wide, but only visible inside their lexical scope.
  // Quantifiers can shadow an outer binding; remove its ID in the inner scope.
  private final case class Scope(resolution: Resolution, owner: Option[String] = None, pureBody: Boolean = false,
                                 result: Option[Spec.Type] = None, var names: Map[String, Binding] = Map.empty,
                                 var symbols: Map[String, Int] = Map.empty, var visible: Binders = Map.empty,
                                 fields: Map[String, Spec.Type] = Map.empty, var receivers: Set[Int] = Set.empty,
                                 entryReceivers: Set[Int] = Set.empty, allowOld: Boolean = true) {
    def nested: Scope = copy()
    def atEntry: Scope = copy(entryReceivers = receivers)
    def postcondition(tpe: Type): Scope = copy(result = Some(lifted(tpe)))

    private def introduce(id: Int, name: String): Unit = {
      require(resolution.ids.add(id), s"duplicate binding id $id")
      symbols.get(name).foreach(previous => visible -= previous)
      symbols += name -> id
    }
    def declare(binding: Spec.Binder): Spec.Binder = {
      introduce(binding.id, binding.name)
      visible += binding.id -> binding
      binding
    }
    def executable(binding: Binding): Unit = {
      names += binding.name -> binding
      // Only modeled references (not arbitrary ghost Refs) can select fields.
      if (binding.tpe.isInstanceOf[ModelType]) receivers += binding.id
      declare(Spec.Binder(binding.id, binding.name, lifted(binding.tpe)))
    }
    def binder(node: JsValue): Spec.Binder = declare(readBinder(node, owner.isDefined))
  }

  private def checkedSpec(node: JsValue, scope: Scope, expected: Spec.Type, permissions: Boolean = false): Spec.Expr = {
    val expr = specExpr(node, scope, permissions)
    require(expr.tpe == expected, s"specification type mismatch: expected $expected, got ${expr.tpe}")
    expr
  }

  private def specExpr(node: JsValue, scope: Scope, permissions: Boolean = false): Spec.Expr = {
    import Spec.{BoolType, IntType, SeqType}
    val tpe = node.specType
    val expr = node.text("kind") match {
      case "ref" =>
        node.shape("kind", "value", "type", "id")
        Spec.Ref(node.reference(scope.visible, tpe))
      case "field" | "resultField" =>
        val receiver = if (node.text("kind") == "resultField") {
          node.shape("kind", "value", "type")
          require(scope.owner.isEmpty && scope.result.contains(Spec.RefType), "expected a modeled result")
          Spec.Result(Spec.RefType)
        } else {
          node.shape("kind", "value", "type", "id")
          val id = node.id
          require(scope.receivers.contains(id), s"unknown model receiver id $id")
          Spec.Ref(scope.visible.getOrElse(id, deserializationError(s"hidden model receiver $id")))
        }
        val name = node.identifier("value")
        val declared = scope.fields.getOrElse(name, deserializationError(s"unknown model field $name"))
        Spec.Field(receiver, name, Spec.lifted(declared), declared)
      case "acc" =>
        require(permissions, "acc is only allowed as a contract or invariant conjunct")
        specExpr(node.parts(1, 1, "type").head, scope) match {
          case field: Spec.Field => Spec.Access(field)
          case _ => deserializationError("acc requires a model field")
        }
      case "result" =>
        node.shape("kind", "type")
        Spec.Result(scope.result.getOrElse(deserializationError("result outside postcondition")))
      case "number" =>
        node.shape("kind", "type", "value")
        val n = node.text("value")
        require(n.matches("[0-9]+"), "invalid specification number")
        Spec.Number(BigInt(n))
      case "bool" =>
        node.shape("kind", "type", "value")
        val value = node.text("value")
        require(value == "true" || value == "false", "invalid specification boolean")
        Spec.Bool(value == "true")
      case "string" =>
        node.shape("kind", "type", "value")
        val spelling = node.text("value")
        require(spelling.matches(""""(?:[^"\\\r\n]|\\[nrt0"\\])*+""""), "invalid specification string")
        Spec.Text(spelling)
      case "unit" =>
        node.shape("kind", "type")
        Spec.UnitValue
      case "old" =>
        require(scope.owner.isEmpty, "old is unavailable in @Pure")
        require(scope.allowOld, "old requires a post-state context")
        val entry = scope.copy(allowOld = false, result = None, receivers = scope.entryReceivers)
        Spec.Old(specExpr(node.parts(1, 1, "type").head, entry))
      case "call" =>
        val name = node.identifier("value")
        require(!scope.symbols.contains(name), s"indirect specification call: $name")
        val callee = scope.resolution.pure.getOrElse(name, deserializationError(s"unknown @Pure function $name"))
        val arity = callee.params.size
        val args = node.parts(arity, arity, "type", "value")
        scope.owner.foreach(scope.resolution.dependency(_, name, scope.pureBody))
        Spec.PureCall(name, args.indices.iterator.map(i => checkedSpec(args(i), scope, callee.params(i).tpe)).toVector,
          callee.result)
      case "sequence" => tpe match {
        case seq: SeqType =>
          Spec.Sequence(node.parts(0, Int.MaxValue, "type").map(checkedSpec(_, scope, seq.element)), seq)
        case _ => deserializationError("expected sequence type")
      }
      case "index" =>
        val parts = node.parts(2, 2, "type")
        Spec.Index(checkedSpec(parts(0), scope, SeqType(tpe)), checkedSpec(parts(1), scope, IntType), tpe)
      case "update" => tpe match {
        case seq: SeqType =>
          val parts = node.parts(3, 3, "type")
          Spec.Update(checkedSpec(parts(0), scope, seq), checkedSpec(parts(1), scope, IntType),
            checkedSpec(parts(2), scope, seq.element))
        case _ => deserializationError("expected sequence type for update")
      }
      case "ifExpr" =>
        val parts = node.parts(3, 3, "type")
        Spec.Conditional(checkedSpec(parts(0), scope, BoolType), checkedSpec(parts(1), scope, tpe),
          checkedSpec(parts(2), scope, tpe))
      case kind @ ("forall" | "exists") =>
        val parts = node.parts(2, Int.MaxValue, "type")
        val inner = scope.nested
        val (binders, groups) = parts.init.span(_.text("kind") == "binder")
        val params = binders.map(inner.binder)
        require(params.nonEmpty && params.distinctBy(_.name).size == params.size, "invalid quantified variables")
        val triggers = groups.map { group =>
          require(kind == "forall" && group.text("kind") == "trigger", "expected a forall trigger")
          val terms = group.parts(1, Int.MaxValue).map(specExpr(_, inner))
          checkTrigger(params, terms)
          terms
        }
        Spec.Quantified(kind, params, triggers, checkedSpec(parts.last, inner, BoolType))
      case "unary" =>
        val operand = specExpr(node.parts(1, 1, "type", "value").head, scope)
        val op = node.text("value")
        val result = op match {
          case "!" if operand.tpe == BoolType => BoolType
          case "+" | "-" if operand.tpe == IntType => IntType
          case "| |" if operand.tpe.isInstanceOf[SeqType] => IntType
          case _ => deserializationError(s"invalid specification unary operation: $op")
        }
        Spec.Unary(op, operand, result)
      case "binary" =>
        val parts = node.parts(2, 2, "type", "value")
        val op = node.text("value")
        // A permission is a resource assertion, never a Boolean value.
        val conjunct = permissions && op == "&&"
        val left = specExpr(parts(0), scope, conjunct)
        val right = checkedSpec(parts(1), scope, left.tpe, conjunct)
        val result = op match {
          case "=" => BoolType
          case "==" | "!=" if left.tpe != Spec.RefType => BoolType
          case "&&" | "||" | "==>" if left.tpe == BoolType => BoolType
          case "<" | "<=" | ">" | ">=" if left.tpe == IntType => BoolType
          case "+" | "-" | "*" | "/" | "%" | "div" | "mod" if left.tpe == IntType => IntType
          case "++" if left.tpe.isInstanceOf[SeqType] => left.tpe
          case _ => deserializationError(s"invalid specification binary operation: $op")
        }
        Spec.Binary(op, left, right, result)
      case kind => deserializationError(s"unknown specification expression: $kind")
    }
    require(tpe == expr.tpe, s"specification type mismatch: expected ${expr.tpe}, got $tpe")
    expr
  }

  private def proof(node: JsValue, outer: Scope, top: Boolean = false): Spec.Proof = {
    require(node.text("kind") == "proof", "expected proof block")
    val scope = outer.nested
    Spec.Proof(node.parts(if (top) 1 else 0, Int.MaxValue).map { stmt =>
      stmt.text("kind") match {
        case kind @ ("let" | "var") =>
          val init = stmt.parts(1, 1, "value", "type", "id").head
          val binding = Spec.Binder(stmt.id, stmt.identifier("value"), stmt.specType, kind == "var")
          val value = checkedSpec(init, scope, binding.tpe)
          Spec.Declare(scope.declare(binding), value)
        case "assign" =>
          val rhs = stmt.parts(1, 1, "value", "type", "id").head
          val target = stmt.reference(scope.visible, stmt.specType)
          require(target.mutable, "proof assignment requires a mutable proof local")
          Spec.Assign(target, checkedSpec(rhs, scope, target.tpe))
        case "assert" => Spec.Assert(checkedSpec(stmt.parts(1, 1).head, scope, Spec.BoolType))
        case "if" =>
          val parts = stmt.parts(2, 3)
          Spec.Branch(checkedSpec(parts(0), scope, Spec.BoolType), proof(parts(1), scope),
            parts.lift(2).map(proof(_, scope)))
        case "while" =>
          val parts = stmt.parts(2, 2)
          Spec.Loop(checkedSpec(parts(0), scope, Spec.BoolType), proof(parts(1), scope))
        case kind => deserializationError(s"unknown proof statement: $kind")
      }
    })
  }

  private def annotations(node: JsValue)(decode: PartialFunction[(String, JsValue), Spec.Clause]): Vector[Annotation] =
    node.field("annotations").items.map { a =>
      val site = a.annotationSite("name")
      val name = a.name
      val tree = decode.applyOrElse((name, a.field("tree")), (_: (String, JsValue)) =>
        deserializationError(s"misplaced @$name"))
      Annotation(name, site, tree)
    }

  private def decreases(tree: JsValue, scope: Scope): Spec.Decreases = {
    require(tree.text("kind") == "decreases", "expected decreases tree")
    Spec.Decreases(tree.parts(1, Int.MaxValue).map(checkedSpec(_, scope, Spec.IntType)))
  }

  private def callProof(node: JsValue, scope: Scope, callee: Signature): Option[Annotation] = {
    var inputs = callee.inputs
    var outputs = callee.outputs
    val evidence = annotations(node) {
      case ("CallProof", tree) =>
        require(tree.text("kind") == "evidence", "expected call evidence")
        Spec.Evidence(tree.parts(1, Int.MaxValue).map { entry =>
          val value = entry.parts(1, 1, "value", "type", "id").head
          entry.text("kind") match {
            case "input" =>
              val formal = entry.reference(inputs, entry.specType)
              inputs -= formal.id
              Spec.Input(formal, checkedSpec(value, scope, formal.tpe))
            case "bind" =>
              require(inputs.isEmpty, "missing call proof input before bind")
              val output = entry.reference(outputs, entry.specType)
              outputs -= output.id
              val alias = scope.binder(value)
              require(alias.declared == output.declared, "witness type mismatch")
              Spec.Witness(output, alias)
            case other => deserializationError(s"unknown call evidence: $other")
          }
        })
    }
    require(evidence.size <= 1, "duplicate call evidence")
    require(inputs.isEmpty, "missing call proof input")
    evidence.headOption
  }

  private def expression(node: JsValue, scope: Scope)(implicit signatures: Signatures): Expr = {
    def arguments(name: String, params: Vector[Binding]): Vector[Expr] = {
      val args = node.field("args").items.map(expression(_, scope))
      require(args.size == params.size && args.indices.forall(i => args(i).tpe == params(i).tpe),
        s"argument mismatch for $name")
      args
    }
    val expr = node.text("kind") match {
      case "ref" =>
        node.shape("kind", "type", "name", "id")
        val binding = scope.names.getOrElse(node.name, deserializationError(s"unbound name: ${node.name}"))
        require(node.id == binding.id, s"binding id mismatch for ${binding.name}")
        Ref(binding)
      case "unit" =>
        node.shape("kind", "type")
        UnitLit
      case "literal" =>
        node.shape("kind", "type", "value")
        node.field("value") match {
          case JsNumber(n) if n.isValidLong => Integer(n.toLong)
          case JsBoolean(b) => BooleanLit(b)
          case _ => deserializationError("invalid literal")
        }
      case "call" =>
        node.shape("kind", "name", "args", "type", "annotations")
        val callee = signatures.getOrElse(node.name, deserializationError(s"unknown function ${node.name}"))
        val args = arguments(node.name, callee.params)
        Call(node.name, args, callee.result, callProof(node, scope, callee))
      case "intrinsic" =>
        node.shape("kind", "target", "args", "type")
        val model = scope.resolution.model.getOrElse(deserializationError("intrinsic call without a model"))
        val target = node.field("target") match {
          case JsNumber(n) if n.isValidInt && n >= 0 && n < model.intrinsics.size => n.toInt
          case _ => deserializationError("invalid intrinsic target")
        }
        val callee = model.intrinsics(target)
        require(!scope.names.contains(callee.name), s"shadowed intrinsic ${callee.name}")
        IntrinsicCall(target, arguments(callee.name, callee.params), callee.returnType)
      case "negate" =>
        node.shape("kind", "type", "value")
        val value = expression(node.field("value"), scope)
        require(value.tpe == Int64, "negation requires Int64")
        Negate(value)
      case "binary" =>
        node.shape("kind", "type", "op", "left", "right")
        val op = operators.getOrElse(node.text("op"), deserializationError("unknown operator"))
        val left = expression(node.field("left"), scope)
        val right = expression(node.field("right"), scope)
        require(left.tpe == right.tpe && (left.tpe == Int64 || left.tpe == Bool && (op == Eq || op == Ne)),
          s"invalid operands: ${left.tpe} ${op.symbol} ${right.tpe}")
        Binary(op, left, right)
      case kind => deserializationError(s"unknown expression: $kind")
    }
    require(expr.tpe.toString == node.text("type"), s"expression type mismatch: expected ${expr.tpe}")
    expr
  }

  // A trailing proof step must not displace a block's implicit value.
  private def block(json: JsValue, outer: Scope, result: Option[Type], outputs: Binders = Map.empty)
                   (implicit signatures: Signatures): Block = {
    val nodes = json.items
    val lastExecutable = nodes.lastIndexWhere { node =>
      val kind = node.text("kind")
      kind != "assert" && kind != "proof"
    }
    require(result.isEmpty || lastExecutable >= 0, "missing return value")
    val scope = outer.nested
    var declared = Set.empty[String]
    nodes.indices.map { i =>
      val node = nodes(i)
      val expected = if (i == lastExecutable) result else None
      val kind = node.text("kind")
      require(expected.isEmpty || kind == "return" || kind == "result" || kind == "if", "missing final return")
      // Decode after evaluating the condition/value: the returned call may
      // have bound a witness. Do not expose output targets as input names.
      var missing = outputs
      def witnesses(fields: String*): Vector[Annotation] = {
        if (!node.asJsObject.fields.contains("witnesses")) {
          node.shape(fields: _*)
          return Vector.empty
        }
        node.shape((fields :+ "witnesses"): _*)
        val tpe = expected.getOrElse(deserializationError("witness on a non-final statement"))
        val after = scope.postcondition(tpe)
        val annotations = node.field("witnesses").items
        require(annotations.nonEmpty, "empty witness list")
        annotations.map { a =>
          val site = a.annotationSite("name")
          val tree = a.field("tree")
          require(a.name == "Witness" && tree.text("kind") == "witness", "expected @Witness")
          val values = tree.parts(1, Int.MaxValue).map { item =>
            require(item.text("kind") == "output", "expected witness assignment")
            val rhs = item.parts(1, 1, "value", "type", "id").head
            val formal = item.reference(missing, item.specType)
            missing -= formal.id
            formal -> checkedSpec(rhs, after, formal.tpe)
          }
          Annotation(a.name, site, Spec.Witnesses(values))
        }
      }
      def checked(key: String, tpe: Type, context: Scope = scope): Expr = {
        val expr = expression(node.field(key), context)
        require(expr.tpe == tpe, s"$kind: expected $tpe, got ${expr.tpe}")
        expr
      }
      kind match {
        case "let" | "var" =>
          node.shape("kind", "name", "type", "value", "id")
          val binding = Binding(node.id, node.name, node.tpe(modelType = scope.resolution.model.map(_.tpe)), kind == "var")
          require(!binding.mutable || !binding.tpe.isInstanceOf[ModelType], "model aliases must be immutable")
          require(!declared(binding.name), s"duplicate local ${binding.name}")
          val init = checked("value", binding.tpe)
          scope.executable(binding)
          declared += binding.name
          Declare(binding, init)
        case "assign" =>
          val op = if (node.asJsObject.fields.contains("op")) {
            node.shape("kind", "target", "op", "value")
            Some(arithmetic.getOrElse(node.text("op"), deserializationError("invalid compound operator")))
          } else {
            node.shape("kind", "target", "value")
            None
          }
          expression(node.field("target"), scope) match {
            case ref: Ref if ref.binding.mutable =>
              require(op.isEmpty || ref.tpe == Int64, "compound assignment requires Int64")
              Assign(ref, op, checked("value", ref.tpe))
            case _ => deserializationError("assignment requires a mutable local")
          }
        case "if" =>
          val condition = checked("condition", Bool)
          val evidence = witnesses("kind", "condition", "then", "else")
          If(condition, block(node.field("then"), scope, expected, missing),
            block(node.field("else"), scope, expected, missing), evidence)
        case "while" =>
          node.shape("kind", "condition", "annotations", "body")
          val head = annotations(node) {
            case ("Invariant", tree) => checkedSpec(tree, scope, Spec.BoolType, permissions = true)
            case ("Decreases", tree) => decreases(tree, scope)
          }
          val loop = scope.nested
          While(checked("condition", Bool, loop), head, block(node.field("body"), loop, None))
        case "assert" | "proof" =>
          val site = node.annotationSite("kind")
          val tree = node.field("tree")
          ProofStep(if (kind == "assert") Annotation("Assert", site, checkedSpec(tree, scope, Spec.BoolType))
                    else Annotation("Proof", site, proof(tree, scope, top = true)))
        case "evaluate" =>
          node.shape("kind", "value")
          expression(node.field("value"), scope) match {
            case call: Call => Evaluate(call)
            case call: IntrinsicCall => Evaluate(call)
            case _ => deserializationError("expected a call statement")
          }
        case "return" | "result" =>
          require(kind != "return" || i == nodes.size - 1, "statement after explicit return")
          val tpe = expected.getOrElse(deserializationError("unexpected return"))
          val value = checked("value", tpe)
          Return(value, kind == "return", witnesses("kind", "value"))
        case _ => deserializationError(s"unknown statement: $kind")
      }
    }.toVector
  }

  private def checkTrigger(params: Vector[Spec.Binder], terms: Vector[Spec.Expr]): Unit = {
    val covered = collection.mutable.Set.empty[Int]
    def visit(e: Spec.Expr): Boolean = e match {
      case Spec.Ref(b) if params.exists(_.id == b.id) => covered += b.id; true
      case Spec.Index(base, index, _) => visit(base) | visit(index)
      case Spec.PureCall(_, args, _) => args.foldLeft(false)((found, arg) => visit(arg) || found)
      case _: Spec.Ref | _: Spec.Field | _: Spec.Number | _: Spec.Bool | _: Spec.Result => false
      case _ => deserializationError("invalid expression in forall trigger")
    }
    terms.foreach { term =>
      require(!term.isInstanceOf[Spec.Ref] && visit(term), "trigger term must apply an operation to a bound variable")
    }
    require(covered.size == params.size, "each trigger group must cover all bound variables")
  }

  private def pureSignature(node: JsValue): PureSignature = {
    if (node.asJsObject.fields.contains("agentSite")) {
      node.shape("name", "visibility", "params", "returnType", "annotations", "body", "agentSite")
      require(node.visibility == "private", "proof helpers must be private")
    } else node.shape("name", "visibility", "params", "returnType", "annotations", "body")
    require(!reservedFunctions(node.name), s"reserved @Pure name: ${node.name}")
    val params = node.field("params").items.map(readBinder(_, pure = true))
    require(params.distinctBy(_.name).size == params.size, "duplicate @Pure parameter")
    PureSignature(params, node.specTypeAt("returnType"))
  }

  private def pureFunction(node: JsValue, resolution: Resolution): PureFunction = {
    val sig = resolution.pure(node.name)
    val scope = Scope(resolution, Some(node.name))
    sig.params.foreach(scope.declare)
    val contracts = annotations(node) {
      case ("Requires", tree) => checkedSpec(tree, scope, Spec.BoolType)
      case ("Ensures", tree) => checkedSpec(tree, scope.copy(result = Some(sig.result)), Spec.BoolType)
      case ("Decreases", tree) => decreases(tree, scope)
    }
    require(contracts.count(_.name == "Decreases") <= 1, "use a single @Decreases with a tuple of measures")
    val body = checkedSpec(node.field("body"), scope.copy(pureBody = true), sig.result)
    val site = node.asJsObject.fields.get("agentSite").map(_ => node.text("agentSite"))
    PureFunction(node.name, node.visibility, sig.params, sig.result, contracts, body, site)
  }

  private def parameters(node: JsValue, resolution: Resolution, modelType: Option[ModelType],
                         fields: Map[String, Spec.Type]): (Vector[Binding], Scope) = {
    val scope = Scope(resolution, fields = fields)
    val params = node.field("params").items.map { p =>
      p.shape("name", "type", "id")
      val param = Binding(p.id, p.name, p.tpe(modelType = modelType), mutable = false)
      scope.executable(param)
      param
    }
    require(scope.names.size == params.size, "duplicate parameter")
    (params, scope.atEntry)
  }

  private def signature(node: JsValue, resolution: Resolution): Signature = {
    node.shape("name", "visibility", "params", "returnType", "annotations", "body")
    require(!resolution.pure.contains(node.name), s"duplicate function ${node.name}")
    val (params, scope) = parameters(node, resolution, resolution.model.map(_.tpe),
      resolution.model.fold(Map.empty[String, Spec.Type])(_.fields))
    val result = node.tpe("returnType", resolution.model.map(_.tpe))

    // All Given IDs are in scope throughout the contract, regardless of source order.
    val givens = node.field("annotations").items.filter(_.name == "Given").map { a =>
      val tree = a.field("tree")
      require(tree.text("kind") == "given", "expected given tree")
      Spec.Given(tree.parts(1, Int.MaxValue).map(scope.binder))
    }
    val clauses = givens.iterator
    var outputs = Map.empty[Int, Spec.Binder]
    def expose(expr: Spec.Expr): Unit = expr match {
      case Spec.Quantified("exists", binders, _, body) =>
        binders.foreach(b => outputs += b.id -> b)
        expose(body)
      case _ =>
    }
    val contracts = annotations(node) {
      case ("Given", _) => clauses.next()
      case ("Requires", tree) => checkedSpec(tree, scope.copy(allowOld = false), Spec.BoolType, permissions = true)
      case ("Ensures", tree) =>
        val expr = checkedSpec(tree, scope.postcondition(result), Spec.BoolType, permissions = true)
        expose(expr)
        expr
      case ("Decreases", tree) => decreases(tree, scope)
    }
    val inputs = givens.iterator.flatMap(_.params).map(b => b.id -> b).toMap
    Signature(params, result, contracts, scope, inputs, outputs)
  }

  private def readModel(node: JsValue, ids: collection.mutable.Set[Int]): Model = {
    node.shape("package", "name", "type", "fields", "intrinsics")
    val pkg = node.text("package")
    require(pkg.split("\\.", -1).forall(s => s.matches("[a-zA-Z_][a-zA-Z_0-9]*") && s != "_"), "invalid model package")
    val name = node.name
    require(name != "Int64" && name != "Bool" && name != "Unit", "expected a generic model")
    val spelling = node.text("type")
    require(spelling == s"$name<Int64>" || spelling == s"$name<Bool>", "invalid model type")
    val tpe = ModelType(spelling)
    val declarations = node.field("fields").items
    val fields = declarations.iterator.map { field =>
      field.shape("name", "type")
      field.name -> field.specTypeAt("type", declaration = true)
    }.toMap
    require(fields.size == declarations.size, "duplicate model field")

    // A standalone assumption may not depend on definitions supplied by its client.
    // Share only the global binding ID space with that client.
    val resolution = new Resolution(Map.empty, None, ids)
    val intrinsics = node.field("intrinsics").items.map { fn =>
      fn.shape("name", "params", "returnType", "annotations")
      val result = fn.tpe("returnType", Some(tpe))
      val (params, scope) = parameters(fn, resolution, Some(tpe), fields)
      require(params.exists(_.tpe == tpe), "intrinsic requires a modeled parameter")
      val contracts = annotations(fn) {
        case ("Requires", tree) => checkedSpec(tree, scope.copy(allowOld = false), Spec.BoolType, permissions = true)
        case ("Ensures", tree) =>
          val expr = checkedSpec(tree, scope.postcondition(result), Spec.BoolType, permissions = true)
          require(tree.text("kind") != "exists", "intrinsics cannot declare ghost outputs")
          expr
      }
      require(contracts.nonEmpty, "missing intrinsic contract")
      require(contracts.forall(_.agentSite.isEmpty), "model contracts cannot be agent evidence")
      Intrinsic(fn.name, params, result, contracts)
    }
    require(intrinsics.nonEmpty, "empty model")
    require(intrinsics.distinctBy(_.name).size == intrinsics.size, "duplicate intrinsic")
    Model(pkg, name, tpe, fields, intrinsics)
  }

  def decode(text: String): Program = {
    val root = text.parseJson
    val modelNode = root.asJsObject.fields.get("model")
    if (modelNode.isDefined) root.shape("version", "pure", "functions", "model")
    else root.shape("version", "pure", "functions")
    require(root.field("version") == JsNumber(8), "expected FormalCangjie v8")
    val pureNodes = root.field("pure").items
    val nodes = root.field("functions").items
    require(pureNodes.nonEmpty || nodes.nonEmpty, "expected at least one function")
    val ids = collection.mutable.Set.empty[Int]
    val model = modelNode.map(readModel(_, ids))
    val resolution = new Resolution(pureNodes.iterator.map(n => n.name -> pureSignature(n)).toMap, model, ids)
    require(resolution.pure.size == pureNodes.size, "@Pure overloads are not supported")
    val pure = pureNodes.map(pureFunction(_, resolution))
    resolution.checkContracts()
    implicit val signatures: Signatures = nodes.iterator.map(n => n.name -> signature(n, resolution)).toMap
    require(signatures.size == nodes.size, "overloads are not supported")
    pure.foreach { f =>
      require(!signatures.contains(f.name), s"duplicate function ${f.name}")
      f.agentSite.foreach(key => require(key.endsWith(":pure") && signatures.contains(key.stripSuffix(":pure")),
        s"invalid proof helper site $key"))
    }
    model.foreach { m =>
      require(signatures.valuesIterator.exists(_.params.exists(_.tpe == m.tpe)), "unused model")
      m.intrinsics.foreach { fn =>
        require(!signatures.contains(fn.name) && !resolution.pure.contains(fn.name), s"duplicate function ${fn.name}")
      }
    }
    Program(pure, nodes.map { node =>
      val sig = signatures(node.name)
      try {
        Function(node.name, node.visibility, sig.params, sig.result, sig.annotations,
          block(node.field("body"), sig.scope, Some(sig.result), sig.outputs))
      } catch {
        case e: IllegalArgumentException => throw new IllegalArgumentException(s"${node.name}: ${e.getMessage}", e)
      }
    }, model)
  }
}
