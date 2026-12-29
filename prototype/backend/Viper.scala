package fcj

import FormalCangjie._
import SilverSpec.{decl, fits, term, validity}
import viper.silver.{ast => v}
import viper.silver.ast.pretty.FastPrettyPrinter
import viper.silver.plugin.standard.termination.DecreasesTuple

object Viper {
  private def typ(t: Type): v.Type = t match {
    case Int64 => v.Int
    case Bool => v.Bool
  }

  private def executable(b: Binding): v.LocalVarDecl = v.LocalVarDecl(s"b${b.id}_${b.name}", typ(b.tpe))()

  private def bounds(vars: Iterable[v.LocalVarDecl]): Vector[v.Exp] =
    vars.iterator.filter(_.typ == v.Int).map(x => fits(x.localVar)).toVector

  private def clauses(as: Vector[Annotation], name: String): Vector[Spec.Expr] =
    as.collect { case Annotation(`name`, _, e: Spec.Expr) => e }

  private def measures(as: Vector[Annotation]): Vector[v.Exp] = {
    val tuples = as.collect { case Annotation("Decreases", _, Spec.Decreases(es)) => es }
    require(tuples.size <= 1, "use a single @Decreases with a tuple of measures")
    tuples.headOption.fold(Vector.empty[v.Exp])(_.map(term))
  }

  private def decreases(tuple: Vector[v.Exp]): Vector[v.Exp] =
    if (tuple.isEmpty) Vector.empty else Vector(DecreasesTuple(tuple)())

  private final case class Post(outputs: Vector[Spec.Binder], body: Spec.Expr)
  private def post(e: Spec.Expr, outputs: Vector[Spec.Binder] = Vector.empty): Post = e match {
    case Spec.Quantified("exists", params, rest) => post(rest, outputs ++ params)
    case _ => Post(outputs, e)
  }

  // Keep the order of the declaration, not the order of named evidence at a call.
  private final class Contract(f: Function) {
    val inputs = f.annotations.collect { case Annotation("Given", _, Spec.Given(bs)) => bs }.flatten
    val posts = clauses(f.annotations, "Ensures").map(post(_))
    val outputs = posts.flatMap(_.outputs)
  }

  private def proof(p: Spec.Proof): v.Seqn = {
    val locals = Vector.newBuilder[v.LocalVarDecl]
    val body = Vector.newBuilder[v.Stmt]
    def assign(binding: Spec.Binder, value: Spec.Expr): Unit = {
      body += v.LocalVarAssign(decl(binding).localVar, term(value))()
      validity(binding).foreach(valid => body += v.Assert(valid)())
    }
    p.statements.foreach {
      case Spec.Declare(binding, value) =>
        locals += decl(binding)
        assign(binding, value)
      case Spec.Assign(binding, value) => assign(binding, value)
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
    v.Seqn(body.result(), locals.result())()
  }

  // A defining equality or an integer bound supplies a candidate, never
  // a premise. Keep every conjunct in the checked postcondition.
  private def candidate(id: Int, e: Spec.Expr): Option[v.Exp] = {
    def edge(op: String, other: Spec.Expr, left: Boolean): Option[v.Exp] = op match {
      case "=" | "==" | ">=" | "<=" => Some(term(other))
      case "<" | ">" =>
        val delta = if ((op == ">") == left) 1 else -1
        Some(v.Add(term(other), v.IntLit(delta)())())
      case _ => None
    }
    e match {
      case Spec.Binary("&&", l, r, _) => candidate(id, l).orElse(candidate(id, r))
      case Spec.Binary(op, Spec.Ref(b), rhs, _) if b.id == id => edge(op, rhs, left = true)
      case Spec.Binary(op, lhs, Spec.Ref(b), _) if b.id == id => edge(op, lhs, left = false)
      case _ => None
    }
  }

  private def witnesses(p: Post): Vector[v.Stmt] = {
    if (p.outputs.isEmpty) return Vector.empty
    val vars = p.outputs.map(decl)
    val values = p.outputs.map(b => candidate(b.id, p.body))
    val names = vars.map(_.name).toSet
    if (values.forall(_.exists(e => !e.existsDefined { case x: v.LocalVar if names(x.name) => () }))) {
      return vars.zip(values).map { case (x, rhs) => v.LocalVarAssign(x.localVar, rhs.get)() }
    }

    // Pure existential elimination. These outputs are fresh, unconstrained
    // and inaccessible to executable/proof code. Prove existence *before*
    // selecting a witness, for exactly the same predicate including validity.
    val predicate = p.outputs.flatMap(validity).foldRight(term(p.body))((a, b) => v.And(a, b)())
    val choices = vars.map(x => v.LocalVarDecl("choose_" + x.name, x.typ)())
    val rename = vars.map(_.localVar).zip(choices.map(_.localVar)).toMap
    val exists = v.Exists(choices, Nil, predicate.replace(rename))()
    Vector(v.Assert(exists)(), v.Inhale(predicate)())
  }

  private def method(f: Function, contracts: Map[String, Contract]): v.Method = {
    val contract = contracts(f.name)
    val params = f.params.map(executable)
    val result = v.LocalVarDecl("ret", typ(f.returnType))()
    var nextId = 0

    // Only executable Int64s have range invariants. Mathematical ghost Ints,
    // including call witnesses and proof temporaries, must never acquire them.
    final class BlockBuilder(var live: Vector[v.LocalVarDecl]) {
      private val locals = Vector.newBuilder[v.LocalVarDecl]
      private val body = Vector.newBuilder[v.Stmt]

      def finish(): v.Seqn = v.Seqn(body.result(), locals.result())()
      private def local(variable: v.LocalVarDecl): v.LocalVar = {
        locals += variable
        variable.localVar
      }
      private def fresh(name: String, tpe: v.Type): v.LocalVar = {
        nextId += 1
        local(v.LocalVarDecl(s"${name}_$nextId", tpe)())
      }
      private def invoke(call: Call, args: Vector[v.Exp]): v.Exp = {
        val target = contracts(call.name)
        val entries = call.proof.toVector.flatMap {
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
        val temp = fresh("call", typ(call.tpe))
        val outputs = target.outputs.map { b =>
          aliases.get(b.id).fold(fresh("unused", SilverSpec.typ(b.tpe)))(a => local(decl(a)))
        }
        body += v.MethodCall("cj_" + call.name, args ++ inputs, temp +: outputs)(v.NoPosition, v.NoInfo, v.NoTrafos)
        temp
      }

      private def evaluate(expr: Expr): v.Exp = expression(expr, invoke) { arithmetic =>
        val temp = fresh("tmp", v.Int)
        body += v.Assert(fits(arithmetic))()
        body += v.LocalVarAssign(temp, arithmetic)()
        temp
      }

      private def block(stmts: Block): v.Seqn = {
        val nested = new BlockBuilder(live)
        nested.emit(stmts)
        nested.finish()
      }

      private def loop(condition: Expr, annotations: Vector[Annotation], steps: Block): Unit = {
        val inv = bounds(live) ++ clauses(annotations, "Invariant").map(term)
        val tuple = measures(annotations)
        if (hasCall(condition)) {
          // Execute a guard call once per test, including the final false test.
          // Calls in this fragment pass only values and cannot mutate the caller.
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
          val guard = expression(condition, invoke) { arithmetic =>
            checks += fits(arithmetic)
            arithmetic
          }
          body += v.While(guard, inv ++ checks.result() ++ decreases(tuple), block(steps))()
        }
      }

      def emit(stmts: Block): Unit = stmts.foreach {
        case Declare(binding, init) =>
          val value = evaluate(init)
          val variable = executable(binding)
          body += v.LocalVarAssign(local(variable), value)()
          live :+= variable
        case Assign(target, value) =>
          val rhs = evaluate(value)
          body += v.LocalVarAssign(executable(target.binding).localVar, rhs)()
        case If(condition, yes, no) =>
          val guard = evaluate(condition)
          body += v.If(guard, block(yes), block(no))()
        case Evaluate(call) => evaluate(call)
        case ProofStep(Annotation("Assert", _, e: Spec.Expr)) => body += v.Assert(term(e))()
        case ProofStep(Annotation("Proof", _, p: Spec.Proof)) => body += proof(p)
        case ProofStep(_) => throw new IllegalArgumentException("expected assertion or proof")
        case While(condition, annotations, steps) => loop(condition, annotations, steps)
        case Return(value, _) =>
          val rhs = evaluate(value)
          body += v.LocalVarAssign(result.localVar, rhs)()
      }

      def exit(): Unit = contract.posts.foreach(p => body ++= witnesses(p))
    }

    val code = new BlockBuilder(params)
    code.emit(f.body)
    // All supported returns are tail positions. Join branches and trailing
    // proof steps before assigning the method's existential outputs once.
    code.exit()
    val pre = bounds(params) ++ contract.inputs.flatMap(validity) ++
      clauses(f.annotations, "Requires").map(term) ++ decreases(measures(f.annotations))
    val post = bounds(Seq(result)) ++ contract.outputs.flatMap(validity) ++ contract.posts.map(p => term(p.body))
    v.Method("cj_" + f.name, params ++ contract.inputs.map(decl), result +: contract.outputs.map(decl),
      pre, post, Some(code.finish()))()
  }

  private def hasCall(expr: Expr): Boolean = expr match {
    case _: Call => true
    case Binary(_, l, r) => hasCall(l) || hasCall(r)
    case _ => false
  }

  private def expression(expr: Expr, invoke: (Call, Vector[v.Exp]) => v.Exp)(checked: v.Exp => v.Exp): v.Exp = expr match {
    case Ref(binding) => executable(binding).localVar
    case Integer(n) => v.IntLit(BigInt(n))()
    case BooleanLit(true) => v.TrueLit()()
    case BooleanLit(false) => v.FalseLit()()
    case call: Call => invoke(call, call.args.map(arg => expression(arg, invoke)(checked)))
    case Binary(op, left, right) =>
      val a = expression(left, invoke)(checked)
      val b = expression(right, invoke)(checked)
      op match {
        case Add => checked(v.Add(a, b)())
        case Sub => checked(v.Sub(a, b)())
        case Lt => v.LtCmp(a, b)()
        case Le => v.LeCmp(a, b)()
        case Gt => v.GtCmp(a, b)()
        case Ge => v.GeCmp(a, b)()
        case Eq => v.EqCmp(a, b)()
        case Ne => v.NeCmp(a, b)()
      }
  }

  def lower(program: Program): v.Program = {
    val contracts = program.functions.iterator.map(f => f.name -> new Contract(f)).toMap
    v.Program(Nil, Nil, Nil, Nil, program.functions.map(method(_, contracts)), Nil)()
  }

  def render(program: Program): String = {
    val silver = lower(program)
    val errors = silver.checkTransitively
    require(errors.isEmpty, errors.mkString("\n"))
    FastPrettyPrinter.pretty(silver) + "\n"
  }
}
