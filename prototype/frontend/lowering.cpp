#include "model_binding.h"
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

const std::string& nameOf(const Decl& decl)
{
    const auto& name = decl.identifier.Val();
    if (decl.identifier.IsRaw() || name.empty() || name == "_" ||
        name.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_") != std::string::npos) {
        reject(decl, "expected an ordinary ASCII identifier");
    }
    return name;
}

const char* operation(const Node& expr, TokenKind op)
{
    switch (op) {
        case TokenKind::ADD: return "+";
        case TokenKind::SUB: return "-";
        case TokenKind::MUL: return "*";
        case TokenKind::DIV: return "/";
        case TokenKind::MOD: return "%";
        case TokenKind::LT: return "<";
        case TokenKind::LE: return "<=";
        case TokenKind::GT: return ">";
        case TokenKind::GE: return ">=";
        case TokenKind::EQUAL: return "==";
        case TokenKind::NOTEQ: return "!=";
        default: reject(expr, "binary operator");
    }
}

namespace {
using Json = nlohmann::ordered_json;

// Agent text is parsed only by SpecChecker, never as executable Cangjie.
// Site numbers are local to the unedited function, independent of proof size.
struct ProofSites {
    bool inspect;
    Json sites = Json::object();
    Json edits = Json::object();
    bool canInfer = false;
    std::string function;
    size_t index = 0;
    size_t memberIndex = 0;

    ProofSites(std::istream* request, bool inspect) : inspect(inspect)
    {
        if (request) {
            auto input = Json::parse(*request);
            edits = std::move(input.at("edits"));
            if (!edits.is_object()) throw std::runtime_error("expected a proof map");
        }
    }

    Json* add(const Node& node, std::vector<Macro>& dest, std::initializer_list<std::string_view> kinds,
        std::string key = {})
    {
        if (!inspect && edits.empty()) return nullptr;
        if (key.empty()) key = function + ":" + std::to_string(++index);
        if (inspect) {
            auto& site = sites[key];
            site = {{"line", node.begin.line}, {"column", node.begin.column}, {"kinds", kinds}};
            return &site;
        }
        auto it = edits.find(key);
        if (it == edits.end()) return nullptr;
        if (!it->is_array()) reject(node, "expected a list of annotations");
        for (const auto& entry : *it) {
            auto kind = entry.at("kind").get<std::string>();
            if (std::find(kinds.begin(), kinds.end(), kind) == kinds.end()) reject(node, "unauthorized proof kind");
            if (kind == "CallProof" && !dest.empty()) reject(node, "duplicate call evidence");
            dest.push_back({kind, entry.at("payload").get<std::string>(), node.begin.line, node.begin.column, nullptr, key});
        }
        edits.erase(it);
        return nullptr;
    }
};

struct Lowering {
    Macros& macros;
    const File& file;
    SpecChecker specs;
    ProofSites& proofs;
    ModelBinding binding;
    bool returnsUnit = false;
    Json expression(const Node& node);
    Json boundCall(const Expr& expr, const char* op = nullptr);
    Json member(const Expr& expr);
    Json statement(const Node& node, bool tail);
    Json block(const Block& body, bool returnsValue);
    Json function(const Decl& decl);

    std::vector<Macro> take(const Node& node)
    {
        auto entry = macros.nodes.extract(&node);
        if (entry.empty()) return {};
        return std::move(entry.mapped());
    }

    // Visit calls after their arguments: a nested call may bind evidence
    // for this one. Fixed source evidence never exposes an editable site.
    Json* callSite(const Node& node, std::vector<Macro>& evidence)
    {
        if (!evidence.empty() || (!proofs.inspect && proofs.edits.empty())) return nullptr;
        // Keep statement, loop and exit anchors independent of members.
        std::string key;
        if (node.astKind != ASTKind::CALL_EXPR) {
            key = proofs.function + ":" + std::to_string(++proofs.memberIndex) + ":m";
        }
        return proofs.add(node, evidence, {"CallProof"}, std::move(key));
    }

    Json annotations(const Node& node)
    {
        Json list = Json::array();
        auto head = take(node);
        if (std::any_of(head.begin(), head.end(), [](const Macro& m) { return m.name == "Decreases"; })) {
            proofs.add(node, head, {"Invariant"});
        } else {
            proofs.add(node, head, {"Invariant", "Decreases"});
        }
        for (auto& macro : head) {
            list.push_back(encodeAnnotation(macro, specs.clause(macro)));
        }
        return list;
    }
};

Json unitValue()
{
    return {{"kind", "unit"}, {"type", "Unit"}};
}

Json unitResult()
{
    return {{"kind", "result"}, {"value", unitValue()}};
}

Json Lowering::member(const Expr& expr)
{
    // Sema moves the receiver, index and setter value into the selected
    // operator call. Lower that call once, in evaluation order.
    const CallExpr* call = nullptr;
    const MemberAccess* access;
    if (expr.astKind == ASTKind::MEMBER_ACCESS) {
        access = &static_cast<const MemberAccess&>(expr);
    } else {
        if (!expr.desugarExpr || expr.desugarExpr->astKind != ASTKind::CALL_EXPR) reject(expr, "expected index operator");
        call = &static_cast<const CallExpr&>(*expr.desugarExpr);
        if (!call->baseFunc || call->baseFunc->astKind != ASTKind::MEMBER_ACCESS) reject(expr, "expected member call");
        access = &static_cast<const MemberAccess&>(*call->baseFunc);
    }
    const auto& receiver = *access->baseExpr;
    const Decl* target = call ? static_cast<const Decl*>(call->resolvedFunction.get()) : access->target.get();
    const auto index = binding.member(expr, target, receiver, call);
    Json args = Json::array();
    args.push_back(expression(receiver));
    if (call) for (const auto& arg : call->args) args.push_back(expression(*arg->expr));
    Json result = {{"kind", "intrinsic"}, {"target", index}, {"type", macros.model.intrinsics[index].result},
        {"args", std::move(args)}};
    auto evidence = take(expr);
    auto* site = callSite(expr, evidence);
    if (site) {
        const auto& member = macros.model.intrinsics[index];
        (*site)["callee"] = member.member == "property" ? member.name : member.member;
    }
    result["annotations"] = specs.memberCall(expr, index, evidence, site);
    return result;
}

Json Lowering::boundCall(const Expr& expr, const char* op)
{
    if (macros.nodes.count(&expr)) reject(expr, "call evidence on a bound member");
    const auto [receiver, argument, target] = binding.boundCall(expr, op);
    Json args = Json::array();
    args.push_back(expression(receiver));
    args.push_back(expression(argument));
    return {{"kind", "intrinsic"}, {"target", target}, {"type", macros.model.intrinsics[target].result},
        {"args", std::move(args)}, {"annotations", Json::array()}};
}

Json Lowering::expression(const Node& node)
{
    switch (node.astKind) {
        case ASTKind::PAREN_EXPR:
            return expression(*static_cast<const ParenExpr&>(node).expr);
        case ASTKind::REF_EXPR: {
            auto target = node.GetTarget();
            if (!target || target->TestAttr(Attribute::ENUM_CONSTRUCTOR) ||
                (target->astKind != ASTKind::FUNC_PARAM && target->astKind != ASTKind::VAR_DECL)) {
                reject(node, "nonlocal reference");
            }
            const auto& name = nameOf(*target);
            return {{"kind", "ref"}, {"name", name}, {"type", binding.valueType(node)},
                {"id", specs.reference(*target, name)}};
        }
        case ASTKind::LIT_CONST_EXPR: {
            const auto& lit = static_cast<const LitConstExpr&>(node);
            if (lit.kind == LitConstKind::UNIT) return unitValue();
            Json result = {{"kind", "literal"}, {"type", scalarType(node)}};
            if (lit.kind == LitConstKind::BOOL) result["value"] = lit.constNumValue.asBoolean;
            else if (lit.kind == LitConstKind::INTEGER && !lit.constNumValue.asInt.IsOutOfRange()) {
                result["value"] = lit.constNumValue.asInt.Int64();
            } else reject(node, "literal");
            return result;
        }
        case ASTKind::UNARY_EXPR: {
            const auto& expr = static_cast<const UnaryExpr&>(node);
            if (expr.desugarExpr || expr.op != TokenKind::SUB) reject(node, "expected built-in negation");
            return {{"kind", "negate"}, {"type", scalarType(node)}, {"value", expression(*expr.expr)}};
        }
        case ASTKind::BINARY_EXPR: {
            const auto& expr = static_cast<const BinaryExpr&>(node);
            const auto* op = operation(node, expr.op);
            if (expr.desugarExpr) return boundCall(expr, op);
            scalarType(*expr.leftExpr);
            scalarType(*expr.rightExpr);
            Json result = {{"kind", "binary"}, {"op", op}, {"type", scalarType(expr)}};
            result["left"] = expression(*expr.leftExpr);
            result["right"] = expression(*expr.rightExpr);
            return result;
        }
        case ASTKind::MEMBER_ACCESS:
        case ASTKind::SUBSCRIPT_EXPR:
            return member(static_cast<const Expr&>(node));
        case ASTKind::CALL_EXPR: {
            const auto& call = static_cast<const CallExpr&>(node);
            if (call.baseFunc && call.baseFunc->astKind == ASTKind::MEMBER_ACCESS) return boundCall(call);
            auto target = call.resolvedFunction;
            if (!call.baseFunc || call.baseFunc->astKind != ASTKind::REF_EXPR || !target ||
                !call.defaultArgs.empty() || call.desugarExpr) {
                reject(node, "expected a direct call without default arguments");
            }
            if (!macros.model.typeParameter.empty()) reject(node, "executable calls in a generic client");
            const bool external = target->curFile.get() != &file;
            Json result;
            if (external) {
                if (macros.nodes.count(&node)) reject(node, "call evidence on an external intrinsic");
                auto index = binding.intrinsic(call);
                result = {{"kind", "intrinsic"}, {"target", index}, {"type", macros.model.intrinsics[index].result},
                    {"args", Json::array()}};
            } else {
                result = {{"kind", "call"}, {"name", nameOf(*target)}, {"type", binding.valueType(node)}, {"args", Json::array()}};
            }
            for (const auto& arg : call.args) {
                if (arg->withInout || !arg->name.Val().empty()) reject(*arg, "expected a positional argument");
                result["args"].push_back(expression(*arg->expr));
            }
            if (external) return result;
            auto evidence = take(node);
            auto* site = callSite(node, evidence);
            if (site) (*site)["callee"] = nameOf(*target);
            result["annotations"] = specs.call(node, *target, evidence, site);
            return result;
        }
        default: reject(node, "expression");
    }
}

bool isCall(const Node& node)
{
    return node.astKind == ASTKind::CALL_EXPR || node.astKind == ASTKind::MEMBER_ACCESS ||
        node.astKind == ASTKind::SUBSCRIPT_EXPR ||
        (node.astKind == ASTKind::BINARY_EXPR && static_cast<const BinaryExpr&>(node).desugarExpr);
}

// Keep implicit results distinct: proof steps can follow them before block exit.
Json Lowering::statement(const Node& node, bool tail)
{
    switch (node.astKind) {
        case ASTKind::VAR_DECL: {
            const auto& local = static_cast<const VarDecl&>(node);
            if (local.isConst || !local.initializer) reject(node, "expected let or var with initializer");
            const auto* type = binding.valueType(local);
            Json result = {{"kind", local.isVar ? "var" : "let"}, {"name", nameOf(local)}, {"type", type}};
            result["value"] = expression(*local.initializer);
            result["id"] = specs.variable(local, nameOf(local), type, false);
            return result;
        }
        case ASTKind::ASSIGN_EXPR: {
            const auto& assign = static_cast<const AssignExpr&>(node);
            if (assign.desugarExpr && !assign.isCompound && assign.leftValue->astKind == ASTKind::SUBSCRIPT_EXPR) {
                return {{"kind", "evaluate"}, {"value", member(assign)}};
            }
            if (assign.desugarExpr || assign.leftValue->astKind != ASTKind::REF_EXPR) reject(node, "expected local assignment");
            Json result = {{"kind", "assign"}};
            if (assign.isCompound) {
                scalarType(*assign.leftValue);
                result["op"] = operation(node, COMPOUND_ASSIGN_EXPR_MAP.at(assign.op));
            }
            result["target"] = expression(*assign.leftValue);
            result["value"] = expression(*assign.rightExpr);
            return result;
        }
        case ASTKind::IF_EXPR: {
            const auto& branch = static_cast<const IfExpr&>(node);
            Json result = {{"kind", "if"}};
            result["condition"] = expression(*branch.condExpr);
            result["then"] = block(*branch.thenBody, tail);
            if (!branch.elseBody) {
                result["else"] = Json::array();
                if (tail && returnsUnit) result["else"].push_back(unitResult());
            } else if (branch.elseBody->astKind == ASTKind::BLOCK) {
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
            if (!tail || (!ret.expr && !returnsUnit)) reject(node, "expected a final return");
            if (ret.expr && ret.expr->astKind == ASTKind::IF_EXPR) return statement(*ret.expr, true);
            Json result = {{"kind", "return"}};
            result["value"] = ret.expr ? expression(*ret.expr) : unitValue();
            return result;
        }
        default:
            if (!tail && !isCall(node)) reject(node, "statement");
            Json result = {{"kind", tail ? "result" : "evaluate"}};
            result["value"] = expression(node);
            return result;
    }
}

// Unlike an assertion, a witness is checked in the scope *after* evaluating
// the result, regardless of which side of an implicit result it was written on.
std::vector<Macro> extractWitnesses(const Node* last, bool returnsValue, std::vector<Macro>& steps)
{
    std::vector<Macro> witnesses;
    auto kept = steps.begin();
    for (auto it = steps.begin(); it != steps.end(); ++it) {
        if (it->name == "Witness") {
            if (!returnsValue || (it->before && it->before != last)) {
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
        statements.push_back(encodeAnnotation(step, specs.clause(step)));
    };
    // Sema's UnitifyIf can append () to a discarded branch. Normalize it
    // before identifying the last source statement and its proof anchors.
    size_t count = body.body.size();
    if (count && (!returnsValue || returnsUnit)) {
        const auto& last = *body.body.back();
        if (last.astKind == ASTKind::LIT_CONST_EXPR && last.TestAttr(Attribute::COMPILER_ADD) &&
            static_cast<const LitConstExpr&>(last).kind == LitConstKind::UNIT) --count;
    }
    auto original = take(body);
    auto witnesses = extractWitnesses(count ? &*body.body[count - 1] : nullptr, returnsValue, original);
    auto next = original.begin();
    auto emitProofs = [&](const Node* anchor) {
        while (next != original.end() && next->before == anchor) append(*next++);
    };
    auto finish = [&](const Node& node, size_t anchor) {
        if (specs.hasOutputs() || proofs.canInfer) {
            auto key = proofs.function + ":" + std::to_string(anchor) + ":w";
            proofs.add(node, witnesses, {"Witness"}, key);
            // checkExits removes this temporary key after checking both arms.
            if (proofs.inspect && specs.hasOutputs()) statements.back()["witnessSite"] = key;
        }
        for (const auto& witness : witnesses) statements.back()["witnesses"].push_back(specs.witness(witness));
    };
    if (returnsValue && returnsUnit && !count) {
        // Empty arms need distinct witness sites, separate from the if join.
        statements.push_back(unitResult());
        finish(body, ++proofs.index);
    }
    size_t anchor = 0;
    for (size_t i = 0; i < count; ++i) {
        const auto& node = *body.body[i];
        const bool last = i + 1 == count;
        emitProofs(&node);
        std::vector<Macro> steps;
        proofs.add(node, steps, {"Assert", "Proof", "Ghost"});
        for (const auto& step : steps) append(step);
        // Anchor before descending into calls/branches. Keep existing step IDs
        // stable even when a helper gains an inferred existential contract.
        anchor = proofs.index;
        const bool tail = returnsValue && last;
        const bool fallthrough = tail && returnsUnit && (node.astKind == ASTKind::VAR_DECL ||
            node.astKind == ASTKind::WHILE_EXPR || node.astKind == ASTKind::ASSIGN_EXPR ||
            (isCall(node) && node.TyKind() != TypeKind::TYPE_UNIT));
        statements.push_back(statement(node, tail && !fallthrough));
        if (fallthrough) statements.push_back(unitResult());
        if (tail) finish(node, anchor);
    }
    emitProofs(nullptr);
    if (count && !returnsValue) {
        // A final call may bind a witness that goes out of scope at the join.
        std::vector<Macro> steps;
        proofs.add(*body.body[count - 1], steps, {"Assert", "Proof"},
            proofs.function + ":" + std::to_string(anchor) + ":after");
        for (const auto& step : steps) append(step);
    }
    if (next != original.end()) reject(body, "lost or reordered proof anchor");
    specs.leave(entry);
    return statements;
}

Json Lowering::function(const Decl& decl)
{
    if (decl.astKind != ASTKind::FUNC_DECL) reject(decl, "expected a top-level function");
    const auto& fn = static_cast<const FuncDecl&>(decl);
    if (fn.generic || fn.isConst || !fn.funcBody) reject(fn, "expected a non-const function");
    const auto& body = *fn.funcBody;
    if (body.generic && macros.model.typeParameter.empty()) reject(fn, "expected a generic ArrayList parameter");
    if (body.paramLists.size() != 1 || body.paramLists[0]->hasVariableLenArg ||
        !body.body || (!body.retType && static_cast<const FuncTy&>(*fn.GetTy()).retTy->kind != TypeKind::TYPE_UNIT)) {
        reject(fn, "expected parameters, a function body and an explicit non-Unit return type");
    }
    if (specs.hasPure(nameOf(fn))) reject(fn, "executable and @Pure declarations share a name");
    const auto* resultType = body.retType ? binding.valueType(*body.retType) : "Unit";
    Json result = {{"name", nameOf(fn)}, {"visibility", functionVisibility(fn)},
        {"params", Json::array()}, {"returnType", resultType}};
    if (body.generic) result["typeParameter"] = macros.model.typeParameter;
    specs.beginContract(fn, resultType);
    for (const auto& param : body.paramLists[0]->params) {
        if (param->isNamedParam || param->assignment || param->hasLetOrVar) reject(*param, "non-positional parameter");
        const auto& name = nameOf(*param);
        const auto* type = binding.valueType(*param);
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
    Json program = {{"version", 8}, {"functions", Json::array()}};
    ProofSites proofs(request, inspect);
    Lowering lowering{macros, file, {}, proofs, ModelBinding(file, macros.model)};
    if (!macros.model.name.empty()) program["model"] = lowering.specs.modelContracts(macros.model);
    // Helpers are proof declarations, not Cangjie source edits. Register
    // them before checking bodies so forward calls use the usual resolver.
    for (const auto& decl : file.decls) {
        if (decl->astKind != ASTKind::FUNC_DECL) reject(*decl, "expected a top-level function");
        std::vector<Macro> helpers;
        proofs.add(*decl, helpers, {"Pure"}, nameOf(*decl) + ":pure");
        for (auto& helper : helpers) macros.pure.push_back({std::move(helper), {}, "private"});
    }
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
        proofs.memberIndex = 0;
        proofs.canInfer = inspect && proofs.sites.contains(proofs.function + ":1");
        lowering.specs.beginBody(fn);
        lowering.returnsUnit = functions[i]["returnType"] == "Unit";
        functions[i]["body"] = lowering.block(*fn.funcBody->body, true);
        lowering.specs.checkExits(fn, functions[i]["body"], inspect ? &proofs.sites : nullptr);
    }
    if (!macros.nodes.empty()) throw std::runtime_error("lost verification macro during semantic analysis");
    if (!proofs.edits.empty()) throw std::runtime_error("unknown proof site: " + proofs.edits.begin().key());
    if (inspect) program["sites"] = std::move(proofs.sites);
    out << program.dump(2) << '\n';
}
} // namespace fcj
