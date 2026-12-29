package fcj

import Spec._
import viper.silver.{ast => v}
import viper.silver.plugin.standard.adt.{Adt, AdtConstructor, AdtConstructorApp, AdtDiscriminatorApp, AdtType}

private[fcj] object SilverSpec {
  // One symbolic element sort per generic client. It has no arithmetic
  // or ordering axioms: the caller must supply any laws used by the proof.
  private val elementDomainName = "Element"
  val elementType: v.DomainType = v.DomainType(elementDomainName, Map.empty[v.TypeVar, v.Type])(Nil)
  private def boundObservation(name: String): String = "element_" + name
  def operatorName(op: FormalCangjie.Op): String = "operator_" + op
  def methodName(name: String): String = "bound_method_" + name
  def elementDomain(bound: FormalCangjie.Bound): v.Domain = {
    val observations = bound.observations.toVector.sortBy(_._1).map { case (name, result) =>
      val params = Seq(v.LocalVarDecl("x", elementType)(), v.LocalVarDecl("y", elementType)())
      v.DomainFunc(boundObservation(name), params, typ(result))(domainName = elementDomainName)
    }
    v.Domain(elementDomainName, observations, Nil)()
  }

  // The ADT fixes the cases of std.core.Ordering, not how elements compare.
  lazy val orderingType: AdtType = AdtType("Ordering", Map.empty[v.TypeVar, v.Type])(Nil)
  lazy val orderingAdt: Adt = {
    val constructors = orderingCases.map { name =>
      AdtConstructor(name, Nil)(v.NoPosition, v.NoInfo, orderingType, orderingType.adtName, v.NoTrafos)
    }
    Adt(orderingType.adtName, constructors)()
  }
  private lazy val orderingValues = orderingAdt.constructors.iterator.map { c =>
    c.name -> AdtConstructorApp(c, Nil, Map.empty[v.TypeVar, v.Type])()
  }.toMap

  def typ(tpe: Type): v.Type = tpe match {
    case IntType | Int64Type | StringType => v.Int
    case BoolType => v.Bool
    case OrderingType => orderingType
    case UnitType | RefType => v.Ref
    case SeqType(element) => v.SeqType(typ(element))
    case _: ElementType => elementType
    case state: StateType => v.DomainType(stateName(state), Map.empty[v.TypeVar, v.Type])(Nil)
  }

  // A program imports one instantiated model. Only its observation is
  // available on abstract states, with no axioms about the representation.
  private def stateName(state: StateType): String = "state_" + state.name
  private def observationName(name: String): String = "observe_" + name
  def stateDomain(a: FormalCangjie.Associated): v.Domain = {
    val domain = stateName(a.state)
    val q = v.LocalVarDecl("q", typ(a.state))()
    val observe = v.DomainFunc(observationName(a.observation), Seq(q), typ(a.representation))(domainName = domain)
    v.Domain(domain, Seq(observe), Nil)()
  }

  def pureName(name: String): String = "pure_" + name
  def ghostField(name: String, tpe: Type): v.Field = v.Field("ghost_" + name, typ(tpe))()
  private def name(b: Binder): String = s"b${b.id}_${b.name}"
  private def variable(b: Binder): v.LocalVar = v.LocalVar(name(b), typ(b.tpe))()
  def decl(b: Binder): v.LocalVarDecl = v.LocalVarDecl(name(b), typ(b.tpe))()

  def fits(value: v.Exp): v.Exp =
    v.And(v.LeCmp(v.IntLit(BigInt(Long.MinValue))(), value)(),
          v.LeCmp(value, v.IntLit(BigInt(Long.MaxValue))())())()

  def validity(b: Binder): Option[v.Exp] = domain(b.declared, variable(b), b.id.toString)
  def resultValidity(tpe: Type): Option[v.Exp] = domain(tpe, v.Result(typ(tpe))(), "Result")

  // Unit is null, opaque references are non-null, and machine integers have
  // a range. These restrictions also apply at the leaves of nested sequences.
  private def domain(declared: Type, expr: v.Exp, id: String): Option[v.Exp] = {
    def valid(tpe: Type, value: v.Exp, depth: Int): Option[v.Exp] = tpe match {
      case UnitType => Some(v.EqCmp(value, v.NullLit()())())
      case RefType => Some(v.NeCmp(value, v.NullLit()())())
      case Int64Type => Some(fits(value))
      case SeqType(element) =>
        val index = v.LocalVarDecl(s"index${id}_$depth", v.Int)()
        val i = index.localVar
        val item = v.SeqIndex(value, i)()
        valid(element, item, depth + 1).map { predicate =>
          val inBounds = v.And(v.LeCmp(v.IntLit(0)(), i)(), v.LtCmp(i, v.SeqLength(value)())())()
          v.Forall(Seq(index), Seq(v.Trigger(Seq(item))()), v.Implies(inBounds, predicate)())()
        }
      case _ => None
    }
    valid(declared, expr, 0)
  }

  // Strings admit only equality. An injection on the finitely many literals
  // extends to a bijection between the two countably infinite domains. Encode
  // decoded UTF-16 units with a leading 1 byte to preserve leading zeroes.
  private def stringCode(spelling: String): BigInt = {
    val bytes = java.nio.ByteBuffer.allocate(1 + 2 * (spelling.length - 2))
    bytes.put(1.toByte)
    var i = 1
    while (i < spelling.length - 1) {
      val ch = spelling(i) match {
        case '\\' =>
          i += 1
          spelling(i) match {
            case 'n' => '\n'
            case 'r' => '\r'
            case 't' => '\t'
            case '0' => 0.toChar
            case '\\' => '\\'
            case '"' => '"'
          }
        case c => c
      }
      bytes.putChar(ch)
      i += 1
    }
    BigInt(new java.math.BigInteger(bytes.array(), 0, bytes.position()))
  }

  // Divide nonnegative magnitudes, then restore the sign for truncation
  // toward zero. Silver checks the divisor at the original evaluation site.
  // Lets keep nested divisions linear in the rendered program.
  def signed(op: String, left: v.Exp, right: v.Exp, id: Int): v.Exp = {
    val dividend = v.LocalVarDecl(s"dividend$id", v.Int)()
    val divisor = v.LocalVarDecl(s"divisor$id", v.Int)()
    val magnitude = v.LocalVarDecl(s"magnitude$id", v.Int)()
    def withSign(value: v.Exp, negative: v.Exp): v.Exp =
      v.CondExp(negative, v.Minus(value)(), value)()

    val x = dividend.localVar
    val y = divisor.localVar
    val xNeg = v.LtCmp(x, v.IntLit(0)())()
    val yNeg = v.LtCmp(y, v.IntLit(0)())()
    val a = withSign(x, xNeg)
    val b = withSign(y, yNeg)
    val result = if (op == "/") v.Div(a, b)() else v.Mod(a, b)()
    val negative = if (op == "/") v.NeCmp(xNeg, yNeg)() else xNeg
    v.Let(dividend, left, v.Let(divisor, right,
      v.Let(magnitude, result, withSign(magnitude.localVar, negative))())())()
  }

  private def fieldPermission(loc: v.FieldAccess, name: String, declared: Type): v.Exp = {
    val permission = v.FieldAccessPredicate(loc, None)()
    domain(declared, loc, name).fold[v.Exp](permission)(valid => v.And(permission, valid)())
  }

  private def predicateName(name: String, inline: Boolean): String =
    (if (inline) "inline_" else "pred_") + name

  private final case class MemberValue(values: Vector[v.Exp], permission: Option[v.Exp])

  // An inline struct has no heap identity. Its predicate takes the field
  // values in declaration order; their locations belong to the outer class.
  def predicates(declarations: Vector[FormalCangjie.Predicate]): (Vector[v.Field], Vector[v.Predicate]) = {
    if (declarations.isEmpty) return (Vector.empty, Vector.empty)
    val outer = declarations.head
    val structs = declarations.tail
    val owner = v.LocalVarDecl("owner", v.Ref)()
    val fields = Vector.newBuilder[v.Field]

    def declared(tpe: String): Type = if (tpe == "Int64") Int64Type else RefType

    def predicate(p: FormalCangjie.Predicate, receiver: Vector[v.LocalVarDecl],
                  members: Map[String, MemberValue], bounds: Vector[v.Exp], inline: Boolean): v.Predicate = {
      val body = expression(p.body, pure = false, members = members)
      val checked = (bounds ++ validity(p.param)).foldRight(body)((check, rest) => v.And(check, rest)())
      v.Predicate(predicateName(p.name, inline), receiver :+ decl(p.param), Some(checked))()
    }

    val members = outer.fields.iterator.zipWithIndex.map { case ((name, tpe), index) =>
      def field(path: String, spelling: String): (v.FieldAccess, v.Exp) = {
        val t = declared(spelling)
        val f = v.Field(s"rep_${index}_$path", typ(t))()
        fields += f
        val loc = v.FieldAccess(owner.localVar, f)()
        (loc, fieldPermission(loc, f.name, t))
      }
      val locations = structs.find(_.owner == tpe.takeWhile(_ != '<')) match {
        case Some(struct) => struct.fields.map { case (child, t) => field(s"${name}_$child", t) }
        case None => Vector(field(name, tpe))
      }
      val (values, permissions) = locations.unzip
      name -> MemberValue(values, Some(permissions.reduceLeft((a, b) => v.And(a, b)())))
    }.toMap
    val nonNull = v.NeCmp(owner.localVar, v.NullLit()())()
    val root = predicate(outer, Vector(owner), members, Vector(nonNull), inline = false)
    val nested = structs.map { p =>
      val params = p.fields.map { case (name, t) => v.LocalVarDecl("member_" + name, typ(declared(t)))() }
      val bindings = p.fields.zip(params)
      val values = bindings.iterator.map { case ((name, _), arg) =>
        name -> MemberValue(Vector(arg.localVar), None)
      }.toMap
      val bounds = bindings.flatMap { case ((name, t), arg) => domain(declared(t), arg.localVar, name) }
      predicate(p, params, values, bounds, inline = true)
    }
    (fields.result(), root +: nested)
  }

  def term(e: Expr): v.Exp = expression(e, pure = false)
  def pureTerm(e: Expr): v.Exp = expression(e, pure = true)

  private def expression(e: Expr, pure: Boolean, members: Map[String, MemberValue] = Map.empty): v.Exp = {
    var nextDivision = 0
    def access(field: Field): v.FieldAccess =
      v.FieldAccess(lower(field.receiver), ghostField(field.name, field.tpe))()
    def lower(expr: Expr): v.Exp = expr match {
      case Ref(binding) => variable(binding)
      case Result(UnitType) if !pure => v.NullLit()()
      case Result(tpe) => if (pure) v.Result(typ(tpe))() else v.LocalVar("ret", typ(tpe))()
      case PureCall(name, args, tpe) =>
        v.FuncApp(pureName(name), args.map(lower))(v.NoPosition, v.NoInfo, typ(tpe), v.NoTrafos)
      case BoundObserve(name, receiver, argument, tpe) =>
        v.DomainFuncApp(boundObservation(name), Seq(lower(receiver), lower(argument)), Map.empty[v.TypeVar, v.Type])(
          v.NoPosition, v.NoInfo, typ(tpe), elementDomainName, v.NoTrafos)
      case BoundCall(op, left, right, tpe) =>
        v.FuncApp(operatorName(op), Seq(lower(left), lower(right)))(v.NoPosition, v.NoInfo, typ(tpe), v.NoTrafos)
      case BoundMethod(name, receiver, argument, tpe) =>
        v.FuncApp(methodName(name), Seq(lower(receiver), lower(argument)))(v.NoPosition, v.NoInfo, typ(tpe), v.NoTrafos)
      case Observe(state, name, argument, tpe) =>
        v.DomainFuncApp(observationName(name), Seq(lower(argument)), Map.empty[v.TypeVar, v.Type])(
          v.NoPosition, v.NoInfo, typ(tpe), stateName(state), v.NoTrafos)
      case Number(n) => v.IntLit(n)()
      case Bool(true) => v.TrueLit()()
      case Bool(false) => v.FalseLit()()
      case OrderingValue(name) => orderingValues(name)
      case Text(spelling) => v.IntLit(stringCode(spelling))()
      case UnitValue => v.NullLit()()
      case Sequence(elements, tpe) =>
        if (elements.isEmpty) v.EmptySeq(typ(tpe.element))()
        else v.ExplicitSeq(elements.map(lower))()
      case Index(base, index, _) => v.SeqIndex(lower(base), lower(index))()
      case Range(base, start, end) => v.SeqDrop(v.SeqTake(lower(base), lower(end))(), lower(start))()
      case Update(base, index, value) => v.SeqUpdate(lower(base), lower(index), lower(value))()
      case field: Field => access(field)
      case Access(field) => fieldPermission(access(field), field.name, field.declared)
      case Member(name, _) => members(name).values.head
      case Own(member) => members(member.name).permission.get
      case PredicateCall(receiver, name, argument) =>
        val args = receiver match {
          case member: Member => members(member.name).values
          case _ => Vector(lower(receiver))
        }
        val target = predicateName(name, inline = receiver.isInstanceOf[Member])
        v.PredicateAccessPredicate(v.PredicateAccess(args :+ lower(argument), target)(), None)()
      case Old(value) => v.Old(lower(value))()
      case Conditional(condition, yes, no) => v.CondExp(lower(condition), lower(yes), lower(no))()
      case Unary(op, operand, _) =>
        val value = lower(operand)
        op match {
          case "+" => value
          case "-" => v.Minus(value)()
          case "!" => v.Not(value)()
          case "| |" => v.SeqLength(value)()
        }
      // For nullary cases equality is a tag test. The discriminator also
      // triggers Silver's ADT exhaustiveness rule for an unknown value.
      case Binary("=", value, OrderingValue(tag), _) =>
        AdtDiscriminatorApp(orderingAdt, tag, lower(value), Map.empty[v.TypeVar, v.Type])()
      case Binary("=", OrderingValue(tag), value, _) =>
        AdtDiscriminatorApp(orderingAdt, tag, lower(value), Map.empty[v.TypeVar, v.Type])()
      case Binary(op, left, right, _) =>
        val a = lower(left)
        val b = lower(right)
        op match {
          case "+" => v.Add(a, b)()
          case "-" => v.Sub(a, b)()
          case "*" => v.Mul(a, b)()
          case "div" => v.Div(a, b)()
          case "mod" => v.Mod(a, b)()
          case "/" | "%" =>
            nextDivision += 1
            signed(op, a, b, nextDivision)
          case "<" => v.LtCmp(a, b)()
          case "<=" => v.LeCmp(a, b)()
          case ">" => v.GtCmp(a, b)()
          case ">=" => v.GeCmp(a, b)()
          case "=" | "==" => v.EqCmp(a, b)()
          case "!=" => v.NeCmp(a, b)()
          case "&&" => v.And(a, b)()
          case "||" => v.Or(a, b)()
          case "==>" => v.Implies(a, b)()
          case "++" => v.SeqAppend(a, b)()
        }
      case Quantified(kind, params, groups, body) =>
        val bindings = params.map(decl)
        val triggers = groups.map(group => v.Trigger(group.map(lower))())
        val domain = params.iterator.flatMap(validity).reduceOption((a, b) => v.And(a, b)())
        val predicate = lower(body)
        def all(p: v.Exp): v.Exp =
          v.Forall(bindings, triggers, domain.fold(p)(g => v.Implies(g, p)()))()
        kind match {
          case "forall" => all(predicate)
          // The termination plugin inhales an existential witness before
          // checking its calls. The dual checks every possible argument
          // without assuming that a witness (or a result) already exists.
          case "exists" if pure => v.Not(all(v.Not(predicate)()))()
          case "exists" => v.Exists(bindings, Nil, domain.fold(predicate)(g => v.And(g, predicate)()))()
        }
    }
    lower(e)
  }
}
