macro package erase

import std.ast.*

// Native observation only. The compiler does not verify the contracts.
public macro ClosureContracts(spec: Tokens, decl: Tokens): Tokens { decl }
public macro Closure(spec: Tokens, expr: Tokens): Tokens { expr }
public macro CallProof(evidence: Tokens, call: Tokens): Tokens { call }
public macro Requires(spec: Tokens, decl: Tokens): Tokens { decl }
public macro Ensures(spec: Tokens, decl: Tokens): Tokens { decl }
public macro Decreases(decl: Tokens): Tokens { decl }
public macro Assert(spec: Tokens): Tokens { Tokens() }
