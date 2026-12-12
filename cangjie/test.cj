import formal.*


@Invariant[ this.f < 10 ]
class X { var f = 0 }

@Requires[ acc(x.f) && x.f < 10 ]
@Ensures[ acc(x.f) && x.f == 10 ] 
func foo(@Ghost x: X): Unit {
    @Invariant(x.f < 10)
    while (x.f < 10) {
        x.f += 1
    }
    @Ghost()
}

main() {
    let x: X = X()
    @Assert(acc(x.f) && x.f == 0)
    foo(x)
    @Assert(acc(x.f) && x.f == 10)
}
