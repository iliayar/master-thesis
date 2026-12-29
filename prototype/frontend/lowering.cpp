#include "spec.h"

#include <algorithm>
#include <nlohmann/json.hpp>
#include <string_view>
#include <unordered_set>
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

// Agent text is parsed only by SpecChecker, never as executable Cangjie.
// Site numbers are local to the unedited function, independent of proof size.
struct ProofSites {
    bool inspect;
    Json sites = Json::object();
    Json edits = Json::object();
    bool canInfer = false;
    std::string function;
    size_t index = 0;

    ProofSites(std::istream* request, bool inspect) : inspect(inspect)
    {
        if (request) {
            auto input = Json::parse(*request);
            edits = std::move(input.at("edits"));
            if (!edits.is_object()) throw std::runtime_error("expected a proof map");
        }
    }

    void add(const Node& node, std::vector<Macro>& dest, std::initializer_list<std::string_view> kinds,
        std::string key = {})
    {
        if (!inspect && edits.empty()) return;
        if (key.empty()) key = function + ":" + std::to_string(++index);
        if (inspect) {
            sites[key] = {{"line", node.begin.line}, {"column", node.begin.column}, {"kinds", kinds}};
            return;
        }
        auto it = edits.find(key);
        if (it == edits.end()) return;
        if (!it->is_array()) reject(node, "expected a list of annotations");
        for (const auto& entry : *it) {
            auto kind = entry.at("kind").get<std::string>();
            if (std::find(kinds.begin(), kinds.end(), kind) == kinds.end()) reject(node, "unauthorized proof kind");
            if (kind == "CallProof" && !dest.empty()) reject(node, "duplicate call evidence");
            dest.push_back({kind, entry.at("payload").get<std::string>(), node.begin.line, node.begin.column});
        }
        edits.erase(it);
    }
};

struct Lowering {
    Macros& macros;
    const File& file;
    SpecChecker specs;
    ProofSites& proofs;
    Json expression(const Node& node);
    Json statement(const Node& node, bool tail);
    Json block(const Block& body, bool returnsValue);
    Json function(const Decl& decl);

    std::vector<Macro> take(const Node& node)
    {
        auto entry = macros.nodes.extract(&node);
        if (entry.empty()) return {};
        return std::move(entry.mapped());
    }

    Json annotations(const Node& node)
    {
        Json list = Json::array();
        auto head = take(node);
        proofs.add(node, head, {"Invariant"});
        for (auto& macro : head) {
            list.push_back({{"name", macro.name}, {"payload", macro.payload}, {"tree", specs.clause(macro)}});
        }
        return list;
    }
};

Json Lowering::expression(const Node& node)
{
    switch (node.astKind) {
        case ASTKind::PAREN_EXPR:
            return expression(*static_cast<const ParenExpr&>(node).expr);
        case ASTKind::REF_EXPR: {
            auto target = node.GetTarget();
            if (!target || (target->astKind != ASTKind::FUNC_PARAM && target->astKind != ASTKind::VAR_DECL)) {
                reject(node, "nonlocal reference");
            }
            const auto& name = nameOf(*target);
            return {{"kind", "ref"}, {"name", name}, {"type", typeOf(node)}, {"id", specs.reference(*target, name)}};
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
        case ASTKind::CALL_EXPR: {
            const auto& call = static_cast<const CallExpr&>(node);
            auto target = call.resolvedFunction;
            if (call.baseFunc->astKind != ASTKind::REF_EXPR || !target || target->curFile.get() != &file ||
                !call.defaultArgs.empty()) {
                reject(node, "expected a direct call to a function in this file");
            }
            Json result = {{"kind", "call"}, {"name", nameOf(*target)}, {"type", typeOf(node)}, {"args", Json::array()}};
            for (const auto& arg : call.args) {
                if (arg->withInout || !arg->name.Val().empty()) reject(*arg, "expected a positional argument");
                result["args"].push_back(expression(*arg->expr));
            }
            // Evaluate arguments first: a nested call may bind evidence for this call.
            auto evidence = take(node);
            if (evidence.empty()) proofs.add(node, evidence, {"CallProof"});
            // Inspection can list a call that still needs a ghost argument.
            // Only strict lowering may feed the backend.
            result["annotations"] = proofs.inspect && evidence.empty()
                ? Json::array() : specs.call(node, *target, evidence);
            return result;
        }
        default: reject(node, "expression");
    }
}

// Keep implicit results distinct: proof steps can follow them before block exit.
Json Lowering::statement(const Node& node, bool tail)
{
    switch (node.astKind) {
        case ASTKind::VAR_DECL: {
            const auto& local = static_cast<const VarDecl&>(node);
            if (local.isConst || !local.initializer) reject(node, "expected let or var with initializer");
            Json result = {{"kind", local.isVar ? "var" : "let"}, {"name", nameOf(local)}, {"type", typeOf(local)}};
            result["value"] = expression(*local.initializer);
            result["id"] = specs.variable(local, nameOf(local), typeOf(local), false);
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
            auto head = specs.depth();
            result["annotations"] = annotations(loop);
            result["condition"] = expression(*loop.condExpr);
            result["body"] = block(*loop.body, false);
            specs.leave(head);
            return result;
        }
        case ASTKind::RETURN_EXPR: {
            const auto& ret = static_cast<const ReturnExpr&>(node);
            if (!tail || !ret.expr) reject(node, "expected a final return with a value");
            if (ret.expr->astKind == ASTKind::IF_EXPR) return statement(*ret.expr, true);
            Json result = {{"kind", "return"}};
            result["value"] = expression(*ret.expr);
            return result;
        }
        default:
            if (!tail && node.astKind != ASTKind::CALL_EXPR) reject(node, "statement");
            Json result = {{"kind", tail ? "result" : "evaluate"}};
            result["value"] = expression(node);
            return result;
    }
}

// Unlike an assertion, a witness is checked in the scope *after* evaluating
// the result, regardless of which side of an implicit result it was written on.
std::vector<Macro> extractWitnesses(const Block& body, bool returnsValue, std::vector<Macro>& steps)
{
    std::vector<Macro> witnesses;
    auto kept = steps.begin();
    for (auto it = steps.begin(); it != steps.end(); ++it) {
        if (it->name == "Witness") {
            if (!returnsValue || (it->before && it->before != &*body.body.back())) {
                specError(*it, 0, "expected a final return or implicit result");
            }
            witnesses.push_back(std::move(*it));
        } else {
            if (kept != it) *kept = std::move(*it);
            ++kept;
        }
    }
    steps.erase(kept, steps.end());
    return witnesses;
}

Json Lowering::block(const Block& body, bool returnsValue)
{
    Json statements = Json::array();
    auto entry = specs.depth();
    auto append = [&](const Macro& step) {
        statements.push_back({{"kind", step.name == "Assert" ? "assert" : "proof"},
            {"payload", step.payload}, {"tree", specs.clause(step)}});
    };
    auto original = take(body);
    auto witnesses = extractWitnesses(body, returnsValue, original);
    auto next = original.begin();
    auto emitProofs = [&](const Node* anchor) {
        while (next != original.end() && next->before == anchor) append(*next++);
    };
    for (size_t i = 0; i < body.body.size(); ++i) {
        const auto& node = *body.body[i];
        const bool last = i + 1 == body.body.size();
        // Sema's UnitifyIf appends () to both arms of a discarded if/else.
        if (last && !returnsValue && node.astKind == ASTKind::LIT_CONST_EXPR &&
            node.TestAttr(Attribute::COMPILER_ADD) && static_cast<const LitConstExpr&>(node).kind == LitConstKind::UNIT) {
            continue;
        }
        emitProofs(&node);
        std::vector<Macro> steps;
        proofs.add(node, steps, {"Assert", "Proof"});
        for (const auto& step : steps) append(step);
        // Anchor before descending into calls/branches. Keep existing step IDs
        // stable even when a helper gains an inferred existential contract.
        const auto anchor = proofs.index;
        statements.push_back(statement(node, returnsValue && last));
        if (returnsValue && last) {
            if (specs.hasOutputs() || proofs.canInfer) {
                auto key = proofs.function + ":" + std::to_string(anchor) + ":w";
                proofs.add(node, witnesses, {"Witness"}, key);
                // checkExits removes this temporary key after checking both arms.
                // An authorized helper can acquire its outputs in the same patch.
                if (proofs.inspect && specs.hasOutputs()) statements.back()["witnessSite"] = key;
            }
            for (const auto& witness : witnesses) statements.back()["witnesses"].push_back(specs.witness(witness));
        }
    }
    emitProofs(nullptr);
    if (next != original.end()) reject(body, "lost or reordered proof anchor");
    specs.leave(entry);
    return statements;
}

Json Lowering::function(const Decl& decl)
{
    if (decl.astKind != ASTKind::FUNC_DECL) reject(decl, "expected a top-level function");
    const auto& fn = static_cast<const FuncDecl&>(decl);
    if (fn.generic || fn.isConst || !fn.funcBody) reject(fn, "expected a non-const, non-generic function");
    const auto& body = *fn.funcBody;
    if (body.generic || body.paramLists.size() != 1 || body.paramLists[0]->hasVariableLenArg ||
        !body.retType || !body.body || body.body->body.empty()) {
        reject(fn, "expected parameters, explicit return type and function body");
    }
    if (specs.hasPure(nameOf(fn))) reject(fn, "executable and @Pure declarations share a name");
    Json result = {{"name", nameOf(fn)}, {"visibility", functionVisibility(fn)},
        {"params", Json::array()}, {"returnType", typeOf(*body.retType)}};
    specs.beginContract(fn, typeOf(*body.retType));
    for (const auto& param : body.paramLists[0]->params) {
        if (param->isNamedParam || param->assignment || param->hasLetOrVar) reject(*param, "non-positional parameter");
        const auto& name = nameOf(*param);
        const auto type = typeOf(*param);
        result["params"].push_back({{"name", name}, {"type", type}, {"id", specs.variable(*param, name, type, true)}});
    }
    auto contracts = take(fn);
    proofs.function = nameOf(fn);
    proofs.index = 0;
    if (result["visibility"] != "public" && contracts.empty()) {
        proofs.add(fn, contracts, {"Requires", "Ensures"});
    }
    result["annotations"] = specs.finishContract(contracts);
    return result;
}
} // namespace

void writeJson(std::ostream& out, const File& file, Macros& macros, std::istream* request, bool inspect)
{
    if (file.decls.empty() && macros.pure.empty()) throw std::runtime_error("expected at least one function");
    Json program = {{"version", 7}, {"functions", Json::array()}};
    ProofSites proofs(request, inspect);
    Lowering lowering{macros, file, {}, proofs};
    program["pure"] = lowering.specs.pureFunctions(macros.pure);
    auto& functions = program["functions"];
    std::unordered_set<std::string> names;
    for (const auto& decl : file.decls) {
        functions.push_back(lowering.function(*decl));
        if (!names.insert(proofs.function).second) reject(*decl, "overloads are not supported");
    }
    for (size_t i = 0; i < file.decls.size(); ++i) {
        const auto& fn = static_cast<const FuncDecl&>(*file.decls[i]);
        proofs.function = nameOf(fn);
        proofs.index = 1; // Slot 1 is reserved for inferred contracts.
        proofs.canInfer = inspect && proofs.sites.contains(proofs.function + ":1");
        lowering.specs.beginBody(fn);
        functions[i]["body"] = lowering.block(*fn.funcBody->body, true);
        lowering.specs.checkExits(fn, functions[i]["body"], inspect ? &proofs.sites : nullptr);
    }
    if (!macros.nodes.empty()) throw std::runtime_error("lost verification macro during semantic analysis");
    if (!proofs.edits.empty()) throw std::runtime_error("unknown proof site: " + proofs.edits.begin().key());
    if (inspect) program["sites"] = std::move(proofs.sites);
    out << program.dump(2) << '\n';
}
} // namespace fcj
