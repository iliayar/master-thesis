package fcj

import FormalCangjie._
import viper.silver.{ast => v}
import viper.silver.ast.pretty.FastPrettyPrinter

object Viper {
  private type Scope = Map[String, v.LocalVarDecl]

  private def typ(t: Type): v.Type = t match {
    case Int64 => v.Int
    case Bool => v.Bool
  }

  private def fits(n: v.Exp): v.Exp =
    v.And(v.LeCmp(v.IntLit(BigInt(Long.MinValue))(), n)(),
          v.LeCmp(n, v.IntLit(BigInt(Long.MaxValue))())())()

  private def bounds(vars: Iterable[v.LocalVarDecl]): Vector[v.Exp] =
    vars.iterator.filter(_.typ == v.Int).map(x => fits(x.localVar)).toVector

  // Visit operands in source order. The enclosing statement decides where
  // a checked operation must be proved (ordinary code vs. a repeated guard).
  private def expression(expr: Expr, scope: Scope, invoke: (Call, Vector[v.Exp]) => v.Exp)
                        (checked: v.Exp => v.Exp): v.Exp = expr match {
    case Ref(binding) => scope(binding.name).localVar
    case Integer(n) => v.IntLit(BigInt(n))()
    case BooleanLit(true) => v.TrueLit()()
    case BooleanLit(false) => v.FalseLit()()
    case call: Call => invoke(call, call.args.map(arg => expression(arg, scope, invoke)(checked)))
    case Binary(op, left, right) =>
      val a = expression(left, scope, invoke)(checked)
      val b = expression(right, scope, invoke)(checked)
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

  private def method(f: Function): v.Method = {
    val params = f.params.map(p => v.LocalVarDecl("arg_" + p.name, typ(p.tpe))())
    val result = v.LocalVarDecl("ret", typ(f.returnType))()
    var nextId = 0

    def block(stmts: Block, outer: Scope): v.Seqn = {
      var scope = outer
      val locals = Vector.newBuilder[v.LocalVarDecl]
      val body = Vector.newBuilder[v.Stmt]

      def local(name: String, tpe: v.Type): v.LocalVarDecl = {
        nextId += 1
        val decl = v.LocalVarDecl(s"${name}_$nextId", tpe)()
        locals += decl
        decl
      }

      def invoke(call: Call, args: Vector[v.Exp]): v.Exp = {
        val temp = local("call", typ(call.tpe)).localVar
        body += v.MethodCall("cj_" + call.name, args, Seq(temp))(v.NoPosition, v.NoInfo, v.NoTrafos)
        temp
      }

      def evaluate(expr: Expr): v.Exp = expression(expr, scope, invoke) { arithmetic =>
        val temp = local("tmp", v.Int).localVar
        body += v.Assert(fits(arithmetic))()
        body += v.LocalVarAssign(temp, arithmetic)()
        temp
      }

      stmts.foreach {
        case Declare(binding, init) =>
          val value = evaluate(init)
          val decl = local("local_" + binding.name, typ(binding.tpe))
          body += v.LocalVarAssign(decl.localVar, value)()
          scope += binding.name -> decl
        case Assign(target, value) =>
          val rhs = evaluate(value)
          body += v.LocalVarAssign(scope(target.binding.name).localVar, rhs)()
        case If(condition, yes, no) =>
          val guard = evaluate(condition)
          body += v.If(guard, block(yes, scope), block(no, scope))()
        case Evaluate(call) => evaluate(call)
        case _: ProofStep => throw new IllegalArgumentException("proof steps require specification checking")
        case While(condition, _, loopBody) =>
          // Guards are pure here. Their arithmetic must be safe on entry and
          // after every iteration, including the final, false evaluation.
          val invariants = Vector.newBuilder[v.Exp]
          invariants ++= bounds(scope.values)
          val guard = expression(condition, scope, (_, _) =>
            throw new IllegalArgumentException("calls in repeated guards require control-flow lowering")) { arithmetic =>
            invariants += fits(arithmetic)
            arithmetic
          }
          // TODO: add user loop invariants and termination measures.
          body += v.While(guard, invariants.result(), block(loopBody, scope))()
        case Return(value, _) =>
          val rhs = evaluate(value)
          body += v.LocalVarAssign(result.localVar, rhs)()
      }
      v.Seqn(body.result(), locals.result())()
    }

    val scope = f.params.iterator.map(_.name).zip(params.iterator).toMap
    // TODO: attach original positions to assertions and lower user contracts separately.
    v.Method("cj_" + f.name, params, Seq(result), bounds(params), bounds(Seq(result)),
      Some(block(f.body, scope)))()
  }

  def lower(program: Program): v.Program = {
    require(!program.hasMacros, "specifications have not been resolved and type-checked")
    v.Program(Nil, Nil, Nil, Nil, program.functions.map(method), Nil)()
  }

  def render(program: Program): String = {
    val silver = lower(program)
    val errors = silver.checkTransitively
    require(errors.isEmpty, errors.mkString("\n"))
    FastPrettyPrinter.pretty(silver) + "\n"
  }
}
