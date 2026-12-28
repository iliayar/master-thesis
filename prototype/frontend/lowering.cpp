#include "formal_cangjie.h"

#include <nlohmann/json.hpp>
#include "cangjie/AST/Node.h"

namespace fcj {
using namespace Cangjie;
using namespace Cangjie::AST;

[[noreturn]] void reject(const Node& node, const char* message)
{
    throw std::runtime_error(std::to_string(node.begin.line) + ":" + std::to_string(node.begin.column) +
        ": unsupported: " + message);
}

namespace {
using Json = nlohmann::ordered_json;

const char* typeOf(const Node& node)
{
    switch (node.TyKind()) {
        case TypeKind::TYPE_INT64: return "Int64";
        case TypeKind::TYPE_BOOLEAN: return "Bool";
        default: reject(node, "expected Int64 or Bool");
    }
}

const std::string& nameOf(const Decl& decl)
{
    const auto& name = decl.identifier.Val();
    if (decl.identifier.IsRaw() || name.empty() || name == "_" ||
        name.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_") != std::string::npos) {
        reject(decl, "expected an ordinary ASCII identifier");
    }
    return name;
}

const char* operation(const BinaryExpr& expr)
{
    // TODO: retain the resolved overflow policy when accepting wrapping arithmetic.
    switch (expr.op) {
        case TokenKind::ADD: return "+";
        case TokenKind::SUB: return "-";
        case TokenKind::LT: return "<";
        case TokenKind::LE: return "<=";
        case TokenKind::GT: return ">";
        case TokenKind::GE: return ">=";
        case TokenKind::EQUAL: return "==";
        case TokenKind::NOTEQ: return "!=";
        default: reject(expr, "binary operator");
    }
}

Json expression(const Node& node)
{
    switch (node.astKind) {
        case ASTKind::PAREN_EXPR:
            return expression(*static_cast<const ParenExpr&>(node).expr);
        case ASTKind::REF_EXPR: {
            auto target = node.GetTarget();
            if (!target || (target->astKind != ASTKind::FUNC_PARAM && target->astKind != ASTKind::VAR_DECL)) {
                reject(node, "nonlocal reference");
            }
            return {{"kind", "ref"}, {"name", nameOf(*target)}, {"type", typeOf(node)}};
        }
        case ASTKind::LIT_CONST_EXPR: {
            const auto& lit = static_cast<const LitConstExpr&>(node);
            Json result = {{"kind", "literal"}, {"type", typeOf(node)}};
            if (lit.kind == LitConstKind::BOOL) result["value"] = lit.constNumValue.asBoolean;
            else if (lit.kind == LitConstKind::INTEGER && !lit.constNumValue.asInt.IsOutOfRange()) {
                result["value"] = lit.constNumValue.asInt.Int64();
            } else reject(node, "literal");
            return result;
        }
        case ASTKind::BINARY_EXPR: {
            const auto& expr = static_cast<const BinaryExpr&>(node);
            Json result = {{"kind", "binary"}, {"op", operation(expr)}, {"type", typeOf(node)}};
            result["left"] = expression(*expr.leftExpr);
            result["right"] = expression(*expr.rightExpr);
            return result;
        }
        // TODO: preserve resolved call targets and source spans for proof diagnostics.
        default: reject(node, "expression");
    }
}

Json block(const Block& body, bool returnsValue);

// A final implicit value is a return, including in the branches of a tail if.
Json statement(const Node& node, bool tail)
{
    switch (node.astKind) {
        case ASTKind::VAR_DECL: {
            const auto& local = static_cast<const VarDecl&>(node);
            if (local.isConst || !local.initializer) reject(node, "expected let or var with initializer");
            Json result = {{"kind", local.isVar ? "var" : "let"}, {"name", nameOf(local)}, {"type", typeOf(local)}};
            result["value"] = expression(*local.initializer);
            return result;
        }
        case ASTKind::ASSIGN_EXPR: {
            const auto& assign = static_cast<const AssignExpr&>(node);
            if (assign.isCompound || assign.leftValue->astKind != ASTKind::REF_EXPR) reject(node, "expected local assignment");
            Json result = {{"kind", "assign"}};
            result["target"] = expression(*assign.leftValue);
            result["value"] = expression(*assign.rightExpr);
            return result;
        }
        case ASTKind::IF_EXPR: {
            const auto& branch = static_cast<const IfExpr&>(node);
            Json result = {{"kind", "if"}};
            result["condition"] = expression(*branch.condExpr);
            result["then"] = block(*branch.thenBody, tail);
            if (!branch.elseBody) result["else"] = Json::array();
            else if (branch.elseBody->astKind == ASTKind::BLOCK) {
                result["else"] = block(static_cast<const Block&>(*branch.elseBody), tail);
            } else if (branch.elseBody->astKind == ASTKind::IF_EXPR) {
                result["else"] = Json::array({statement(*branch.elseBody, tail)});
            } else reject(*branch.elseBody, "else branch");
            return result;
        }
        case ASTKind::WHILE_EXPR: {
            const auto& loop = static_cast<const WhileExpr&>(node);
            Json result = {{"kind", "while"}};
            result["condition"] = expression(*loop.condExpr);
            result["body"] = block(*loop.body, false);
            return result;
        }
        case ASTKind::RETURN_EXPR: {
            const auto& ret = static_cast<const ReturnExpr&>(node);
            if (!tail || !ret.expr) reject(node, "expected a final return with a value");
            return statement(*ret.expr, true);
        }
        default:
            if (!tail) reject(node, "statement");
            Json result = {{"kind", "return"}};
            result["value"] = expression(node);
            return result;
    }
}

Json block(const Block& body, bool returnsValue)
{
    Json statements = Json::array();
    for (size_t i = 0; i < body.body.size(); ++i) {
        const auto& node = *body.body[i];
        const bool last = i + 1 == body.body.size();
        // Sema's UnitifyIf appends () to both arms of a discarded if/else.
        if (last && !returnsValue && node.astKind == ASTKind::LIT_CONST_EXPR &&
            node.TestAttr(Attribute::COMPILER_ADD) && static_cast<const LitConstExpr&>(node).kind == LitConstKind::UNIT) {
            continue;
        }
        statements.push_back(statement(node, returnsValue && last));
    }
    return statements;
}

Json function(const Decl& decl)
{
    if (decl.astKind != ASTKind::FUNC_DECL) reject(decl, "expected a top-level function");
    const auto& fn = static_cast<const FuncDecl&>(decl);
    if (!fn.modifiers.empty() || fn.generic || fn.isConst || !fn.funcBody) reject(fn, "function modifiers or generics");
    const auto& body = *fn.funcBody;
    if (body.generic || body.paramLists.size() != 1 || body.paramLists[0]->hasVariableLenArg ||
        !body.retType || !body.body || body.body->body.empty()) {
        reject(fn, "expected parameters, explicit return type and function body");
    }
    Json result = {{"name", nameOf(fn)}, {"params", Json::array()}, {"returnType", typeOf(*body.retType)}};
    for (const auto& param : body.paramLists[0]->params) {
        if (param->isNamedParam || param->assignment || param->hasLetOrVar) reject(*param, "non-positional parameter");
        result["params"].push_back({{"name", nameOf(*param)}, {"type", typeOf(*param)}});
    }
    result["body"] = block(*body.body, true);
    return result;
}
} // namespace

void writeJson(std::ostream& out, const File& file)
{
    if (file.decls.empty()) throw std::runtime_error("expected at least one function");
    Json program = {{"version", 2}, {"functions", Json::array()}};
    for (const auto& decl : file.decls) program["functions"].push_back(function(*decl));
    out << program.dump(2) << '\n';
}
} // namespace fcj
