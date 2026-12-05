macro package formal

import std.ast.*

// Standalone erasing mode of the annotation syntax in ../formal.cj. Unlike
// its debugging Ghost macro, a proof-only declaration never reaches runtime.
public macro Requires(spec: Tokens, decl: Tokens): Tokens { decl }
public macro Ensures(spec: Tokens, decl: Tokens): Tokens { decl }
public macro Given(spec: Tokens, decl: Tokens): Tokens { decl }
public macro Assert(spec: Tokens): Tokens { Tokens() }
public macro Invariant(spec: Tokens): Tokens { Tokens() }
public macro Predicate(decl: Tokens): Tokens { Tokens() }
public macro Ghost(decl: Tokens): Tokens { Tokens() }
public macro Protocol(target: Tokens, decl: Tokens): Tokens { Tokens() }
