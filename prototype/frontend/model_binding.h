#pragma once

#include "formal_cangjie.h"

#include "cangjie/Lex/Token.h"

namespace Cangjie::AST {
struct CallExpr;
struct Expr;
struct Ty;
}

namespace fcj {
const std::string& nameOf(const Cangjie::AST::Decl& decl);
const char* scalarType(const Cangjie::AST::Node& node);
const char* operation(const Cangjie::AST::Node& expr, Cangjie::TokenKind op);

struct BoundCall {
    const Cangjie::AST::Expr& receiver;
    const Cangjie::AST::Expr& argument;
    size_t target;
};

// The model describes existing declarations. Only Sema selects call targets.
class ModelBinding {
    const Model& model;
    const Cangjie::AST::Ty* instance = nullptr;
    const Cangjie::AST::Decl* parameter = nullptr;
    const Cangjie::AST::Decl* ordering = nullptr;
    std::unordered_map<const Cangjie::AST::Decl*, size_t> targets;

    bool isInstance(const Cangjie::AST::Ty& ty) const;

public:
    ModelBinding(const Cangjie::AST::File& file, Model& model);
    const char* valueType(const Cangjie::AST::Node& node) const;
    BoundCall boundCall(const Cangjie::AST::Expr& expr, const char* op) const;
    size_t intrinsic(const Cangjie::AST::CallExpr& call) const;
    size_t member(const Cangjie::AST::Expr& expr, const Cangjie::AST::Decl* target,
        const Cangjie::AST::Expr& receiver, const Cangjie::AST::CallExpr* call) const;
};
} // namespace fcj
