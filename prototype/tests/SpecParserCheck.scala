package fcj

import Spec._

object SpecParserCheck {
  def main(args: Array[String]): Unit = {
    val x = Name("x")
    val y = Name("y")
    val one = Number(1)
    val int = TypeName(Seq("Int"), Nil)
    def assertion(s: String) = SpecParser.parse("Assert", s)
    assert(assertion(" x = 1 + x * y ==> x == y ==> !false ") ==
      Binary("==>", Binary("=", x, Binary("+", one, Binary("*", x, y))),
        Binary("==>", Binary("==", x, y), Unary("!", Bool(false)))))
    assert(assertion("x - (y - 1)") == Binary("-", x, Binary("-", y, one)))
    assert(assertion("forall x: Int :: x < |y.items| ==> y.items[x] != 0") ==
      Quantified("forall", Seq(Binder("x", int)), Binary("==>",
        Binary("<", x, Unary("| |", Select(y, "items"))),
        Binary("!=", Index(Select(y, "items"), x), Number(0)))))
    assert(assertion("/* = */ x[0] == \")\" // ]\n") ==
      Binary("==", Index(x, Number(0)), Text("\")\"")))
    assert(assertion("9_223_372_036_854_775_808") == Number(BigInt(1) << 63))
    assert(SpecParser.parse("Given", "x: Seq<Option<C.Q>>, y: Int") == Given(Seq(
      Binder("x", TypeName(Seq("Seq"), Seq(TypeName(Seq("Option"), Seq(TypeName(Seq("C", "Q"), Nil)))))),
      Binder("y", int))))
    assert(SpecParser.parse("CallProof", "given a = f(x,y), b = (); bind q as next") ==
      Evidence(Seq(Input("a", Call(Name("f"), Seq(x, y))), Input("b", UnitValue)), Seq(Witness("q", "next"))))
    assert(SpecParser.parse("Proof", "x = y; if (x = 1) { package (x --* y) { fold p(x) } } else { step() }") ==
      Proof(Seq(Assign("x", y), Branch(Binary("=", x, one),
        Proof(Seq(Package(Binary("--*", x, y), Proof(Seq(Action("fold", Call(Name("p"), Seq(x)))))))),
        Some(Proof(Seq(Invoke(Call(Name("step"), Nil)))))))))

    for ((macroName, invalid) <- Seq(
      "Given" -> "x: Seq<Int", "Requires" -> "a; b", "Invariant" -> "forall x: Int ::",
      "Ensures" -> "result = old(x) extra", "Assert" -> "x ==> ", "Decreases" -> "x,",
      "CallProof" -> "given x == y", "CallProof" -> "bind q as", "Proof" -> "x.field = 1",
      "Proof" -> "inhale(true)", "Proof" -> "if (ok) { assume false }", "Proof" -> "fold p(); garbage")) {
      try {
        SpecParser.parse(macroName, invalid)
        sys.error(s"accepted @$macroName: $invalid")
      } catch {
        case e: IllegalArgumentException => assert(e.getMessage.contains(s"@$macroName payload:"))
      }
    }
  }
}
