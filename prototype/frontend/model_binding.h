#pragma once

#include "formal_cangjie.h"

namespace Cangjie::AST {
struct CallExpr;
struct FuncDecl;
struct Ty;
}

namespace fcj {
const char* scalarType(const Cangjie::AST::Node& node);

// The model describes existing declarations. Only Sema selects call targets.
class ModelBinding {
    const Model& model;
    const Cangjie::AST::Ty* instance = nullptr;
    std::unordered_map<const Cangjie::AST::FuncDecl*, size_t> targets;

public:
    ModelBinding(const Cangjie::AST::File& file, Model& model);
    const char* valueType(const Cangjie::AST::Node& node) const;
    size_t intrinsic(const Cangjie::AST::CallExpr& call) const;
};
} // namespace fcj
