package fcj

import FormalCangjie._
import viper.silver.{ast => v}
import viper.silver.ast.pretty.FastPrettyPrinter

object Viper {
  private def fits(n: v.Exp): v.Exp =
    v.And(v.LeCmp(v.IntLit(BigInt(Long.MinValue))(), n)(),
          v.LeCmp(n, v.IntLit(BigInt(Long.MaxValue))())())()

  private def method(f: Function): v.Method = {
    val params = f.params.map(p => v.LocalVarDecl(p.name, v.Int)())
    val locals = f.steps.map(s => v.LocalVarDecl(s.target.name, v.Int)())
    val slots = params ++ locals
    val result = v.LocalVarDecl("ret", v.Int)()
    def operand(x: Value): v.Exp = x match {
      case Slot(i) => slots(i).localVar
      case Literal(n) => v.IntLit(BigInt(n))()
    }

    val body = Vector.newBuilder[v.Stmt]
    for (Step(target, op, left, right) <- f.steps) {
      val a = operand(left)
      val b = operand(right)
      val expression = op match {
        case Add => v.Add(a, b)()
        case Sub => v.Sub(a, b)()
      }
      // Checking just the return value would miss intermediate overflow.
      body += v.Assert(fits(expression))()
      body += v.LocalVarAssign(slots(target.index).localVar, expression)()
    }
    body += v.LocalVarAssign(result.localVar, operand(f.result))()
    // TODO: attach original positions to assertions and lower user contracts separately.
    v.Method("cj_" + f.name, params, Seq(result), params.map(p => fits(p.localVar)),
      Seq(fits(result.localVar)), Some(v.Seqn(body.result(), locals)()))()
  }

  def lower(program: Program): v.Program =
    v.Program(Nil, Nil, Nil, Nil, program.functions.map(method), Nil)()

  def render(program: Program): String = {
    val silver = lower(program)
    val errors = silver.checkTransitively
    require(errors.isEmpty, errors.mkString("\n"))
    FastPrettyPrinter.pretty(silver) + "\n"
  }
}
