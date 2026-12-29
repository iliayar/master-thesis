package fcj

import FormalCangjie._
import SilverSpec.{decl, fits, pureTerm, term, validity}
import viper.silver.{ast => v}
import viper.silver.ast.pretty.FastPrettyPrinter
import viper.silver.plugin.standard.termination.DecreasesTuple

object Viper {
  private def typ(t: Type): v.Type = t match {
    case Int64 => v.Int
    case Bool => v.Bool
    case OrderingType => SilverSpec.orderingType
    case _: ModelType | UnitType => v.Ref
    case _: Element => SilverSpec.elementType
  }

  private def executable(b: Binding): v.LocalVarDecl = v.LocalVarDecl(s"b${b.id}_${b.name}", typ(b.tpe))()

  private def valid(value: v.Exp, tpe: Type): Option[v.Exp] = tpe match {
    case Int64 => Some(fits(value))
    case _: ModelType => Some(v.NeCmp(value, v.NullLit()())())
    case UnitType => Some(v.EqCmp(value, v.NullLit()())())
    case Bool | OrderingType | _: Element => None
  }

  private def bounds(vars: Vector[Binding]): Vector[v.Exp] =
    vars.flatMap(b => valid(executable(b).localVar, b.tpe))

  private def ordinaryResult(tpe: Type): Vector[v.LocalVarDecl] =
    if (tpe == UnitType) Vector.empty else Vector(v.LocalVarDecl("ret", typ(tpe))())

  private def clauses(as: Vector[Annotation], name: String): Vector[Spec.Expr] =
    as.collect { case Annotation(`name`, _, e: Spec.Expr) => e }

  private def measures(as: Vector[Annotation], lower: Spec.Expr => v.Exp = term): Vector[v.Exp] = {
    val tuples = as.collect { case Annotation("Decreases", _, Spec.Decreases(es)) => es }
    require(tuples.size <= 1, "use a single @Decreases with a tuple of measures")
    tuples.headOption.fold(Vector.empty[v.Exp])(_.map(lower))
  }

  private def decreases(tuple: Vector[v.Exp]): Vector[v.Exp] =
    if (tuple.isEmpty) Vector.empty else Vector(DecreasesTuple(tuple)())

  private def function(f: PureFunction): v.Function = {
    val pre = f.params.flatMap(validity) ++ clauses(f.annotations, "Requires").map(pureTerm)
    val post = SilverSpec.resultValidity(f.returnType).toVector ++ clauses(f.annotations, "Ensures").map(pureTerm)
    val rank = measures(f.annotations, pureTerm)
    // The plugin only compares ranks on recursive edges. Evaluate every
    // component on entry too, so it must be defined on the entire domain.
    val body = rank.indices.foldRight(pureTerm(f.body)) { (i, rest) =>
      v.Let(v.LocalVarDecl(s"measure$i", v.Int)(), rank(i), rest)()
    }
    v.Function(SilverSpec.pureName(f.name), f.params.map(decl), SilverSpec.typ(f.returnType),
      pre :+ DecreasesTuple(rank)(), post, Some(body))()
  }

  // Check the concrete body on all representation values, independently
  // of the domain function used by clients and predicates.
  private def implementation(a: Associated): v.Function =
    v.Function("impl_" + a.observation, Seq(decl(a.parameter)), SilverSpec.typ(a.representation),
      Seq(DecreasesTuple(Nil)()), Nil, Some(pureTerm(a.body)))()

  private final case class Post(outputs: Vector[Spec.Binder], body: Spec.Expr)
  private def post(e: Spec.Expr, outputs: Vector[Spec.Binder] = Vector.empty): Post = e match {
    case Spec.Quantified("exists", params, _, rest) => post(rest, outputs ++ params)
    case _ => Post(outputs, e)
  }

  // Keep the order of the declaration, not the order of named evidence at a call.
  private final class Contract(val name: String, params: Vector[Binding], val returnType: Type,
                               annotations: Vector[Annotation]) {
    val inputs = annotations.collect { case Annotation("Given", _, Spec.Given(bs)) => bs }.flatten
    private val posts = clauses(annotations, "Ensures").map(post(_))
    val outputs = posts.flatMap(_.outputs)
    val result = ordinaryResult(returnType)
    val parameterBounds = bounds(params)

    // Only external declarations have no body. All calls must establish
    // both the ordinary and ghost parameter domains before the contract.
    def lower(body: Option[v.Seqn], rank: Vector[v.Exp] = Vector.empty): v.Method = {
      val pre = parameterBounds ++ inputs.flatMap(validity) ++ clauses(annotations, "Requires").map(term) ++ decreases(rank)
      val postconditions = result.flatMap(r => valid(r.localVar, returnType)) ++
        outputs.flatMap(validity) ++ posts.map(p => term(p.body))
      v.Method(name, params.map(executable) ++ inputs.map(decl), result ++ outputs.map(decl),
        pre, postconditions, body)()
    }
  }

  private class Statements {
    private val locals = Vector.newBuilder[v.LocalVarDecl]
    protected val body = Vector.newBuilder[v.Stmt]

    def finish(): v.Seqn = v.Seqn(body.result(), locals.result())()
    protected def local(variable: v.LocalVarDecl): v.LocalVar = {
      locals += variable
      variable.localVar
    }
    protected def proof(p: Spec.Proof): v.Seqn = {
      val nested = new Statements
      nested.emitProof(p)
      nested.finish()
    }
    protected def declareGhost(binding: Spec.Binder, value: Spec.Expr): Option[v.Exp] =
      assignGhost(local(decl(binding)), value, validity(binding))

    private def assignGhost(target: v.LocalVar, value: Spec.Expr, check: Option[v.Exp]): Option[v.Exp] = {
      body += v.LocalVarAssign(target, term(value))()
      check.foreach(valid => body += v.Assert(valid)())
      check
    }

    private def emitProof(p: Spec.Proof): Unit = {
      p.statements.foreach {
        case Spec.Declare(binding, value) => declareGhost(binding, value)
        case Spec.Assign(binding, value) => assignGhost(decl(binding).localVar, value, validity(binding))
        case Spec.Assert(value) => body += v.Assert(term(value))()
        case Spec.Branch(condition, yes, no) =>
          body += v.If(term(condition), proof(yes), no.fold(v.Seqn(Nil, Nil)())(proof))()
        case Spec.Loop(condition, steps) =>
          // Erased loops cannot rely on partial correctness. Infer a candidate
          // distance from the guard; the termination plugin must prove it falls.
          val guard = term(condition)
          val rank = condition match {
            case Spec.Binary("<" | "<=", l, r, _) => v.Sub(term(r), term(l))()
            case Spec.Binary(">" | ">=", l, r, _) => v.Sub(term(l), term(r))()
            case _ => v.CondExp(guard, v.IntLit(1)(), v.IntLit(0)())()
          }
          body += v.While(guard, decreases(Vector(rank)), proof(steps))()
      }
    }
  }

  private def method(f: Function, contracts: Map[String, Contract], imported: Vector[Contract]): v.Method = {
    val contract = contracts(f.name)
    var nextId = 0

    final class BlockBuilder(var live: Vector[v.Exp]) extends Statements {
      def checkMeasure(value: v.Exp): Unit = body += v.LocalVarAssign(fresh("measure", v.Int), value)()
      private def fresh(name: String, tpe: v.Type): v.LocalVar = {
        nextId += 1
        local(v.LocalVarDecl(s"${name}_$nextId", tpe)())
      }
      private def primitive(call: IntrinsicCall, args: Vector[v.Exp]): v.Exp =
        callMethod(imported(call.target), args, call.proof)

      private def invoke(call: Call, args: Vector[v.Exp]): v.Exp =
        callMethod(contracts(call.name), args, call.proof)

      private def callMethod(target: Contract, args: Vector[v.Exp], evidence: Option[Annotation]): v.Exp = {
        val entries = evidence.toVector.flatMap {
          case Annotation("CallProof", _, Spec.Evidence(es)) => es
          case _ => throw new IllegalArgumentException("expected call evidence")
        }
        val supplied = entries.collect { case Spec.Input(b, e) => b.id -> e }.toMap
        val aliases = entries.collect { case Spec.Witness(b, alias) => b.id -> alias }.toMap
        val inputs = target.inputs.map { b =>
          val saved = fresh("given", SilverSpec.typ(b.tpe))
          body += v.LocalVarAssign(saved, term(supplied(b.id)))()
          saved
        }
        val outputs = target.outputs.map { b =>
          aliases.get(b.id).fold(fresh("unused", SilverSpec.typ(b.tpe)))(a => local(decl(a)))
        }
        // Unit has no ordinary output. Still emit the call and bind all witnesses.
        val temp = Option.when(target.returnType != UnitType)(fresh("call", typ(target.returnType)))
        body += v.MethodCall(target.name, args ++ inputs, temp.toVector ++ outputs)(v.NoPosition, v.NoInfo, v.NoTrafos)
        temp.getOrElse(v.NullLit()())
      }

      private def evaluate(expr: Expr): v.Exp = expression(expr, invoke, primitive) { (arithmetic, safe) =>
        val temp = fresh("tmp", v.Int)
        body += v.Assert(safe)()
        body += v.LocalVarAssign(temp, arithmetic)()
        temp
      }

      private def block(stmts: Block): v.Seqn = {
        val nested = new BlockBuilder(live)
        nested.emit(stmts)
        nested.finish()
      }

      private def loop(condition: Expr, annotations: Vector[Annotation], steps: Block): Unit = {
        val inv = live ++ clauses(annotations, "Invariant").map(term)
        val tuple = measures(annotations)
        if (hasCall(condition)) {
          // Execute a guard call once per test, including the final false test.
          // Recheck the invariant after the final test as well: a modeled
          // call may change the heap even when the guard becomes false.
          val running = fresh("testing", v.Bool)
          body += v.LocalVarAssign(running, v.TrueLit()())()
          val test = new BlockBuilder(live)
          val guard = test.evaluate(condition)
          val stop = v.Seqn(Seq(v.LocalVarAssign(running, v.FalseLit()())()), Nil)()
          test.body += v.If(guard, block(steps), stop)()
          val rank = if (tuple.isEmpty) tuple else v.CondExp(running, v.IntLit(1)(), v.IntLit(0)())() +: tuple
          body += v.While(running, inv ++ decreases(rank), test.finish())()
        } else {
          // Guard arithmetic has to be defined even on the last, false test.
          val checks = Vector.newBuilder[v.Exp]
          val guard = expression(condition, invoke, primitive) { (arithmetic, safe) =>
            checks += safe
            arithmetic
          }
          body += v.While(guard, inv ++ checks.result() ++ decreases(tuple), block(steps))()
        }
      }

      private def assignWitnesses(annotations: Vector[Annotation]): Unit = annotations.foreach {
        case Annotation("Witness", _, Spec.Witnesses(values)) =>
          values.foreach { case (output, value) =>
            body += v.LocalVarAssign(decl(output).localVar, term(value))()
          }
        case _ => throw new IllegalArgumentException("expected @Witness")
      }

      def emit(stmts: Block): Unit = stmts.foreach {
        case Declare(binding, init) =>
          val value = evaluate(init)
          val variable = executable(binding)
          body += v.LocalVarAssign(local(variable), value)()
          valid(variable.localVar, binding.tpe).foreach(check => live :+= check)
        case Assign(target, op, value) =>
          // Only local targets are admitted. A call cannot alias or write the local.
          val rhs = evaluate(op.fold(value)(Binary(_, target, value)))
          body += v.LocalVarAssign(executable(target.binding).localVar, rhs)()
        case If(condition, yes, no, witnesses) =>
          val guard = evaluate(condition)
          body += v.If(guard, block(yes), block(no))()
          assignWitnesses(witnesses)
        case Evaluate(call) => evaluate(call)
        case ProofStep(Annotation("Assert", _, e: Spec.Expr)) => body += v.Assert(term(e))()
        case ProofStep(Annotation("Proof", _, p: Spec.Proof)) => body += proof(p)
        case ProofStep(Annotation("Ghost", _, Spec.Proof(Vector(Spec.Declare(binding, value))))) =>
          declareGhost(binding, value).foreach(check => live :+= check)
        case ProofStep(_) => throw new IllegalArgumentException("expected assertion, proof or ghost declaration")
        case While(condition, annotations, steps) => loop(condition, annotations, steps)
        case Return(value, _, witnesses) =>
          val rhs = evaluate(value)
          contract.result.foreach(r => body += v.LocalVarAssign(r.localVar, rhs)())
          assignWitnesses(witnesses)
      }
    }

    val code = new BlockBuilder(contract.parameterBounds)
    val rank = measures(f.annotations)
    rank.foreach(code.checkMeasure)
    code.emit(f.body)
    contract.lower(Some(code.finish()), rank)
  }

  private def hasCall(expr: Expr): Boolean = expr match {
    case _: Call | _: IntrinsicCall => true
    case Negate(value) => hasCall(value)
    case Binary(_, l, r) => hasCall(l) || hasCall(r)
    case _ => false
  }

  private def expression(expr: Expr, invoke: (Call, Vector[v.Exp]) => v.Exp, primitive: (IntrinsicCall, Vector[v.Exp]) => v.Exp)
                        (checked: (v.Exp, v.Exp) => v.Exp): v.Exp = {
    var nextDivision = 0
    def bounded(value: v.Exp): v.Exp = checked(value, fits(value))
    def lower(e: Expr): v.Exp = e match {
      case Ref(binding) => executable(binding).localVar
      case Integer(n) => v.IntLit(BigInt(n))()
      case BooleanLit(true) => v.TrueLit()()
      case BooleanLit(false) => v.FalseLit()()
      case UnitLit => v.NullLit()()
      case call: IntrinsicCall => primitive(call, call.args.map(lower))
      case call: Call => invoke(call, call.args.map(lower))
      case Negate(value) => bounded(v.Minus(lower(value))())
      case Binary(op, left, right) =>
        val a = lower(left)
        val b = lower(right)
        op match {
          case Add => bounded(v.Add(a, b)())
          case Sub => bounded(v.Sub(a, b)())
          case Mul => bounded(v.Mul(a, b)())
          case Div | Mod =>
            // Min / -1 overflows, but Min % -1 is defined and equals zero.
            val nonzero = v.NeCmp(b, v.IntLit(0)())()
            val safe = if (op == Mod) nonzero else v.And(nonzero, v.Or(
              v.NeCmp(a, v.IntLit(BigInt(Long.MinValue))())(), v.NeCmp(b, v.IntLit(-1)())())())()
            nextDivision += 1
            checked(SilverSpec.signed(op.symbol, a, b, nextDivision), safe)
          case Lt => v.LtCmp(a, b)()
          case Le => v.LeCmp(a, b)()
          case Gt => v.GtCmp(a, b)()
          case Ge => v.GeCmp(a, b)()
          case Eq => v.EqCmp(a, b)()
          case Ne => v.NeCmp(a, b)()
        }
    }
    lower(expr)
  }

  def lower(program: Program): v.Program = {
    val contracts = program.functions.iterator.map { f =>
      f.name -> new Contract("cj_" + f.name, f.params, f.returnType, f.annotations)
    }.toMap
    val model = program.model.toVector
    val associated = model.flatMap(_.associated)
    val (representation, predicates) = SilverSpec.predicates(model.flatMap(_.predicates))
    val fields = model.flatMap(_.fields.toVector.sortBy(_._1).map {
      case (name, tpe) => SilverSpec.ghostField(name, tpe)
    })
    val definitions = Vector.newBuilder[v.Function]
    val imported = model.flatMap(_.intrinsics).zipWithIndex.map { case (m, i) =>
      val annotations = m.form match {
        case member: BoundMember => m.definition.fold(m.annotations) { case (index, rhs) =>
          // Factor the defining equality through the same checked function
          // used in assertions, so quantified laws match the method result.
          val element = Spec.ElementType(m.params.head.tpe.toString)
          def arg(b: Binding) = Spec.Ref(Spec.Binder(b.id, b.name, element))
          val left = arg(m.params.head)
          val right = arg(m.params(1))
          val (name, call) = member match {
            case Operator(op) => (SilverSpec.operatorName(op), Spec.BoundCall(op, left, right, rhs.tpe))
            case Method => (SilverSpec.methodName(m.name), Spec.BoundMethod(m.name, left, right, rhs.tpe))
          }
          val pre = clauses(m.annotations, "Requires").map(pureTerm)
          definitions += v.Function(name, m.params.map(executable), typ(m.returnType),
            pre :+ DecreasesTuple(Nil)(), Nil, Some(pureTerm(rhs)))()
          val equation = Spec.Binary("=", Spec.Result(rhs.tpe), call, Spec.BoolType)
          m.annotations.updated(index, m.annotations(index).copy(tree = equation))
        }
        case _ => m.annotations
      }
      new Contract(s"intrinsic_$i", m.params, m.returnType, annotations)
    }
    val methods = imported.map(_.lower(None)) ++ program.functions.map(method(_, contracts, imported))
    val functions = definitions.result() ++ program.pure.map(function) ++ associated.map(implementation)
    val bound = model.flatMap(_.bound)
    val domains = bound.map(SilverSpec.elementDomain) ++ associated.map(SilverSpec.stateDomain)
    v.Program(domains, fields ++ representation, functions, predicates, methods, bound.map(_ => SilverSpec.orderingAdt))()
  }

  def render(program: Program): String = {
    val silver = lower(program)
    val errors = silver.checkTransitively
    require(errors.isEmpty, errors.mkString("\n"))
    // Silver auto-imports the order only for nonempty tuples. An unranked
    // recursive call must still generate a failed decrease, not a missing domain.
    val imports = if (silver.functions.nonEmpty) "import <decreases/int.vpr>\n\n" else ""
    val assumptions = program.model.fold("") { m =>
      s"// Client proof assuming contracts of ${m.pkg}.${m.tpe}${m.boundAssumption}\n"
    }
    assumptions + imports + FastPrettyPrinter.pretty(silver) + "\n"
  }
}
