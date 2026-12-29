macro package formal

import std.ast.*

public macro Pure(decl: Tokens): Tokens { Tokens() }
public macro Given(spec: Tokens, decl: Tokens): Tokens { decl }
public macro Decreases(spec: Tokens, decl: Tokens): Tokens { decl }
public macro Decreases(spec: Tokens): Tokens { Tokens() }
public macro CallProof(evidence: Tokens, call: Tokens): Tokens { call }
public macro Proof(steps: Tokens): Tokens { Tokens() }
public macro Witness(values: Tokens): Tokens { Tokens() }

public macro Assert(input: Tokens): Tokens {
    println("Assert: ${input.toString()}")
    Tokens()
}

public macro Requires(input: Tokens, args: Tokens): Tokens {
    let decl = parseDecl(args);
    println("Requires(${decl.identifier.value}): ${input.toString()}")
    args
}

public macro Ensures(input: Tokens, args: Tokens): Tokens {
    let decl = parseDecl(args);
    println("Ensures(${decl.identifier.value}): ${input.toString()}")
    args
}

public macro Invariant(input: Tokens): Tokens {
    println("Invariant: ${input.toString()}")
    Tokens()
}

public macro Invariant(input: Tokens, args: Tokens): Tokens {
    let decl = parseDecl(args);
    println("Invariant(${decl.identifier.value}): ${input.toString()}")
    args
}

public macro Ghost(args: Tokens): Tokens {
    println("Ghost: ${args.toString()}")
    args
}

// public macro While(input: Tokens, args: Tokens): Tokens {
//     let decl = parseDecl(args);
//     println("Ensures(${decl.identifier.value}): ${input.toString()}")
//     args
// }
