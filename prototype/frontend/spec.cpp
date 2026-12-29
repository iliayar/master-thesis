#include "spec.h"

#include <algorithm>
#include <nlohmann/json.hpp>
#include <stdexcept>
#include <unordered_set>

namespace fcj {
namespace {
using Json = nlohmann::ordered_json;

Json encode(const SpecNode& node)
{
    Json tree = {{"kind", node.kind}};
    if (!node.value.empty()) tree["value"] = node.value;
    if (!node.type.empty()) tree["type"] = node.type;
    if (node.id) tree["id"] = node.id;
    if (!node.children.empty()) {
        auto& children = tree["children"] = Json::array();
        for (const auto& child : node.children) children.push_back(encode(child));
    }
    return tree;
}

std::string logical(const std::string& type)
{
    return type == "Int64" ? "Int" : type;
}

bool sequence(const std::string& type)
{
    return type.compare(0, 4, "Seq<") == 0 && type.back() == '>';
}

std::string element(const std::string& type)
{
    return type.substr(4, type.size() - 5);
}

bool emptySequence(const SpecNode& node)
{
    return node.kind == "sequence" && node.children.empty();
}
} // namespace

Json encodeAnnotation(const Macro& macro, Json tree)
{
    Json result;
    if (macro.name == "Assert" || macro.name == "Proof" || macro.name == "Ghost") {
        result["kind"] = macro.name == "Assert" ? "assert" : macro.name == "Ghost" ? "ghost" : "proof";
    } else {
        result["name"] = macro.name;
    }
    if (!macro.agentSite.empty()) result["agentSite"] = macro.agentSite;
    result["tree"] = std::move(tree);
    return result;
}

[[noreturn]] void specError(const Macro& macro, size_t offset, const std::string& message)
{
    auto line = macro.line;
    auto column = macro.column;
    for (size_t i = 0; i < offset; ++i) {
        if (macro.payload[i] == '\n') {
            ++line;
            column = 1;
        } else {
            ++column;
        }
    }
    throw std::runtime_error(std::to_string(line) + ":" + std::to_string(column) + ": @" + macro.name + ": " + message);
}

void SpecChecker::fail(const SpecNode& node, const std::string& message) const
{
    specError(*macro, node.offset, message);
}

const SpecChecker::Symbol* SpecChecker::lookup(const std::string& name) const
{
    for (auto it = scope.rbegin(); it != scope.rend(); ++it) {
        if (it->name == name) return &*it;
    }
    return nullptr;
}

int SpecChecker::variable(const Node& decl, const std::string& name, const std::string& type, bool parameter)
{
    const auto* previous = lookup(name);
    if (previous && !previous->declaration) reject(decl, "executable declaration hides a ghost binding");
    scope.push_back({name, logical(type), nextId++, parameter ? Origin::Parameter : Origin::Local, &decl});
    return scope.back().id;
}

int SpecChecker::reference(const Node& decl, const std::string& name) const
{
    const auto* binding = lookup(name);
    if (!binding || binding->declaration != &decl) reject(decl, "reference disagrees with compiler target");
    return binding->id;
}

void SpecChecker::bind(SpecNode& node, Origin origin, std::string type)
{
    if (node.value == "_" || node.value == "result" || node.value == "old") {
        fail(node, "reserved binding '" + node.value + "'");
    }
    if (origin != Origin::Quantified && lookup(node.value)) fail(node, "duplicate binding '" + node.value + "'");
    node.id = nextId++;
    // Keep the declared domain on the binder. Reads lift Int64 to mathematical
    // Int, including inside sequences, without losing the binder's range.
    if (definition || node.type.empty() || type == stateType) node.type = type;
    scope.push_back({node.value, std::move(type), node.id, origin});
}

bool SpecChecker::hasBound() const
{
    return model && !model->typeParameter.empty() && (!checkingModel || boundMember) &&
        (!definition || definition->generic);
}

std::string SpecChecker::declaredType(SpecNode& node) const
{
    const bool symbolic = model && !model->typeParameter.empty();
    const bool inScope = !definition || definition->generic || checkingModel;
    if (!boundMember && !stateType.empty() && (!symbolic || inScope) &&
        (node.type == stateType || (inMember && node.type == model->associated.name))) {
        return stateType;
    }
    size_t first = 0, end = node.type.size();
    while (end - first >= 5 && node.type.compare(first, 4, "Seq<") == 0 && node.type[end - 1] == '>') {
        first += 4;
        --end;
    }
    if (symbolic && inScope && node.type.compare(first, end - first,
        boundMember ? model->bound.generic : model->typeParameter) == 0) {
        if (boundMember) node.type.replace(first, end - first, model->typeParameter);
        return node.type;
    }
    auto base = logical(node.type.substr(first, end - first));
    if (base == "Ordering" && hasBound()) return node.type;
    if (definition && (base == "Int8" || base == "Int16" || base == "Int32" || base == "IntNative" ||
        base == "UInt8" || base == "UInt16" || base == "UInt32" || base == "UInt64" || base == "UIntNative")) {
        base = "Int";
    }
    if (base != "Int" && base != "Bool" && base != "String" && base != "Unit" && base != "Ref") {
        fail(node, "unknown specification type '" + node.type + "'");
    }
    return node.type.substr(0, first) + base + node.type.substr(end);
}

std::string SpecChecker::check(SpecNode& node, const std::string& expected)
{
    node.type = infer(node, expected);
    // A modeled object has an identity, not an implicit permission to its fields.
    if (model && node.type == model->type) node.type = "Ref";
    if (!expected.empty() && node.type != expected) fail(node, "expected " + expected + ", got " + node.type);
    return node.type;
}

// Representation fields are visible only inside their declaring predicate.
std::string SpecChecker::member(SpecNode& node)
{
    if (!predicate || node.kind != "select" || node.children[0].kind != "ref" || node.children[0].value != "this") {
        fail(node, "expected a field of this in a predicate definition");
    }
    for (const auto& field : predicate->fields) {
        if (field.name != node.value) continue;
        node.kind = "member";
        node.children.clear();
        node.type = field.type == "Int64" ? "Int" : "Ref";
        return field.type;
    }
    fail(node, "unknown predicate field '" + node.value + "'");
}

std::string SpecChecker::infer(SpecNode& node, const std::string& expected)
{
    const auto& kind = node.kind;
    auto& args = node.children;
    if (kind == "number") return "Int";
    if (kind == "bool") return "Bool";
    if (kind == "unit") return "Unit";
    if (kind == "string") return "String";
    if (kind == "ref") {
        const auto* binding = lookup(node.value);
        if (node.value == "result" && (purePostcondition || macro->name == "Ensures" || macro->name == "Witness")) {
            if (binding || inOld) fail(node, "ambiguous or unavailable result");
            node.kind = "result";
            node.value.clear();
            return definition ? definition->result : current->result;
        }
        if (!binding) fail(node, "unbound name '" + node.value + "'");
        if (inOld && binding->origin != Origin::Parameter && binding->origin != Origin::Given &&
            binding->origin != Origin::Quantified) fail(node, "not available at entry: " + node.value);
        node.id = binding->id;
        return binding->type;
    }
    if (kind == "call") return callType(node, expected);
    if (kind == "select" && args[0].kind == "ref" && args[0].value == "Ordering" &&
        !lookup("Ordering") && hasBound()) {
        if (node.value != "LT" && node.value != "GT" && node.value != "EQ") fail(node, "unknown Ordering case");
        node.kind = "ordering";
        args.clear();
        return "Ordering";
    }
    if (kind == "select" && args[0].kind == "ref" && args[0].value == "Int64" && !lookup("Int64")) {
        // Use the same trees as decimal literals. The magnitude of Min is
        // outside Int64, so keep it unsigned until mathematical negation.
        if (node.value == "Max") {
            node.kind = "number";
            node.value = "9223372036854775807";
            args.clear();
            return "Int";
        }
        if (node.value != "Min") fail(node, "expected Int64.Max or Int64.Min");
        node.kind = "unary";
        node.value = "-";
        args[0].kind = "number";
        args[0].value = "9223372036854775808";
        return check(args[0], "Int");
    }
    if (kind == "select") {
        auto& ref = args.front();
        if (predicate && ref.kind == "ref" && ref.value == "this") {
            if (member(node) != "Int64") fail(node, "expected a scalar field");
            return "Int";
        }
        if (predicate && node.value == "contents") {
            if (member(ref).compare(0, 9, "RawArray<") != 0) fail(node, "expected raw storage");
            node.kind = "storage";
            return fields.at(node.value);
        }
        const auto* receiver = model && ref.kind == "ref" ? lookup(ref.value) : nullptr;
        const bool result = model && !definition && ref.kind == "ref" && ref.value == "result" &&
            (macro->name == "Ensures" || macro->name == "Witness") && current->result == model->type;
        if (node.value == "size" && !result && (!receiver || receiver->type != model->type)) {
            if (!sequence(check(ref))) fail(node, ".size requires a sequence");
            // Keep the checked sequence-length operator stable for proof replay.
            node.kind = "unary";
            node.value = "| |";
            return "Int";
        }
        if (definition) fail(node, "heap access and predicate unfolding are forbidden in @Pure");
        if (!result && (!receiver || receiver->type != model->type)) fail(ref, "expected a modeled receiver");
        if (model->imported) fail(node, "use the declared state predicate, not a ghost field on the receiver");
        check(ref, "Ref");
        node.kind = result ? "resultField" : "field";
        node.id = ref.id;
        auto field = fields.find(node.value);
        if (field == fields.end()) fail(node, "unknown ghost field '" + node.value + "'");
        args.clear();
        return field->second;
    }
    if (definition && kind == "unfolding") fail(node, "heap access and predicate unfolding are forbidden in @Pure");
    if (kind == "sequence") {
        std::string item = sequence(expected) ? element(expected) : "";
        if (item.empty()) {
            auto first = std::find_if_not(args.begin(), args.end(), emptySequence);
            if (first == args.end()) fail(node, "cannot infer sequence element type");
            item = check(*first);
        }
        for (auto& arg : args) if (arg.type.empty()) check(arg, item);
        return "Seq<" + item + ">";
    }
    if (kind == "range") {
        auto type = check(args[0], expected);
        if (!sequence(type)) fail(node, "expected sequence for subrange");
        check(args[1], "Int");
        check(args[2], "Int");
        return type;
    }
    if (kind == "index" || kind == "update") {
        auto type = check(args[0], kind == "update" ? expected : "");
        if (!sequence(type)) fail(args[0], "indexing requires a sequence");
        check(args[1], "Int");
        if (kind == "index") return element(type);
        check(args[2], element(type));
        return type;
    }
    if (kind == "unary") {
        if (node.value == "!") return check(args[0], "Bool");
        if (node.value == "-" || node.value == "+") return check(args[0], "Int");
        fail(node, "unsupported unary operator: " + node.value);
    }
    // Infer a common type from either side when one operand is [].
    auto same = [&](SpecNode& left, SpecNode& right, const std::string& hint) {
        if (emptySequence(left)) return check(left, check(right, hint));
        return check(right, check(left, hint));
    };
    if (kind == "ifExpr") {
        check(args[0], "Bool");
        return same(args[1], args[2], expected);
    }
    if (kind == "binary") {
        const auto& op = node.value;
        if (op == "=") {
            same(args[0], args[1], "");
            return "Bool";
        }
        if (op == "++") {
            auto type = same(args[0], args[1], expected);
            if (!sequence(type)) fail(node, "concatenation requires sequences");
            return type;
        }
        if (op == "--*") fail(node, "resource assertions are not supported");
        if (op == "&&" || op == "||" || op == "==>") {
            check(args[0], "Bool");
            check(args[1], "Bool");
            return "Bool";
        }
        const bool equality = op == "==" || op == "!=";
        const auto type = equality ? same(args[0], args[1], "") : check(args[0]);
        const bool bound = model && type == model->typeParameter;
        if (!equality) {
            if (!bound && type != "Int") fail(args[0], "expected Int, got " + type);
            check(args[1], type);
        }
        if (bound) {
            const auto target = boundResults.find(op);
            if (checkingModel || target == boundResults.end()) {
                fail(node, "no pure contract for bound operator " + op);
            }
            node.kind = "boundCall";
            return target->second;
        }
        if (equality) {
            if (type == "Ref") fail(node, "use logical '=' for reference identity");
            if (type == "Ordering") fail(node, "use logical '=' for Ordering cases");
            return "Bool";
        }
        if (op == "<" || op == "<=" || op == ">" || op == ">=") return "Bool";
        if (op == "+" || op == "-" || op == "*" || op == "/" || op == "%") return "Int";
        fail(node, "unsupported binary operator: " + op);
    }
    if (kind == "forall" || kind == "exists") {
        auto outer = depth();
        for (size_t i = 0; i + 1 < args.size(); ++i) {
            auto& param = args[i];
            if (param.kind == "trigger") {
                for (auto& term : param.children) check(term);
                continue;
            }
            for (size_t j = outer; j < depth(); ++j) {
                if (scope[j].name == param.value) fail(param, "duplicate quantified variable");
            }
            bind(param, Origin::Quantified, declaredType(param));
        }
        check(args.back(), "Bool");
        leave(outer);
        return "Bool";
    }
    fail(node, "unsupported specification expression: " + kind);
}

std::string SpecChecker::callType(SpecNode& node, const std::string& expected)
{
    auto& args = node.children;
    const auto& callee = args.front();
    if (hasBound() && callee.kind == "select" && callee.children.front().kind != "type") {
        auto call = [&](const char* kind, const std::string& result) {
            if (args.size() != 2) fail(node, "expected one argument to " + callee.value);
            auto select = std::move(args.front());
            args.front() = std::move(select.children.front());
            check(args[0], model->typeParameter);
            check(args[1], model->typeParameter);
            node.kind = kind;
            node.value = std::move(select.value);
            return result;
        };
        for (const auto& op : model->bound.observations) {
            if (op.name == callee.value) return call("boundObserve", op.type);
        }
        // Never justify a library contract with that same contract.
        if (!checkingModel) {
            const auto target = boundResults.find(callee.value);
            if (target != boundResults.end()) return call("boundMethod", target->second);
        }
    }
    if (!boundMember && !stateType.empty()) {
        const auto& observation = model->associated.observation;
        const bool qualified = callee.kind == "select" && callee.children.front().kind == "type";
        const bool local = inMember && callee.kind == "ref" && callee.value == observation && !lookup(callee.value);
        if (qualified || local) {
            if (qualified && (callee.children.front().value != model->type || callee.value != observation)) {
                fail(callee, "unknown associated observation for " + model->type);
            }
            if (args.size() != 2) fail(node, "expected one state argument to " + observation);
            node.kind = "observe";
            node.value = observation;
            args.erase(args.begin());
            check(args.front(), stateType);
            return fields.at("contents");
        }
        if (callee.kind == "select") fail(callee, "predicate requires a contract or invariant conjunct");
    }
    if (callee.kind != "ref" || lookup(callee.value)) fail(callee, "expected a direct specification function");
    node.value = std::move(args.front().value);
    args.erase(args.begin());
    if (node.value == "old") {
        if (definition || predicate || boundMember || args.size() != 1 || inOld || macro->name == "Requires") {
            fail(node, "expected old(expression) in a method post-state context");
        }
        node.kind = "old";
        node.value.clear();
        inOld = true;
        auto type = check(args.front(), expected);
        inOld = false;
        return type;
    }
    if (node.value == "div" || node.value == "mod") {
        if (args.size() != 2) fail(node, "expected two integer arguments");
        node.kind = "binary";
        check(args[0], "Int");
        check(args[1], "Int");
        return "Int";
    }
    auto target = pure.find(node.value);
    if (target == pure.end()) fail(node, "expected a specification function, got '" + node.value + "'");
    const auto& signature = target->second;
    if (signature.generic && definition && !definition->generic) fail(node, "generic helper outside its bound");
    if (args.size() != signature.params.size()) fail(node, "wrong argument count for " + node.value);
    for (size_t i = 0; i < args.size(); ++i) check(args[i], signature.params[i]);
    return signature.result;
}

void SpecChecker::proof(SpecNode& node)
{
    auto outer = depth();
    for (auto& step : node.children) {
        auto& args = step.children;
        if (step.kind == "let" || step.kind == "var") {
            auto type = check(args[0], step.type.empty() ? "" : declaredType(step));
            const bool user = macro->name == "Ghost" && macro->agentSite.empty();
            bind(step, step.kind == "let" ? Origin::Let : user ? Origin::UserVar : Origin::Var, type);
        } else if (step.kind == "assign") {
            const auto* target = lookup(step.value);
            if (!target || (target->origin != Origin::Var &&
                !(target->origin == Origin::UserVar && macro->agentSite.empty()))) {
                fail(step, "assignment requires a mutable proof local owned by the author of the assignment");
            }
            step.id = target->id;
            step.type = target->type;
            check(args[0], step.type);
        } else if (step.kind == "assert") {
            check(args[0], "Bool");
        } else if (step.kind == "if" || step.kind == "while") {
            check(args[0], "Bool");
            proof(args[1]);
            if (args.size() == 3) proof(args[2]);
        } else {
            fail(step, "unsupported proof statement: " + step.kind);
        }
    }
    if (macro->name != "Ghost") leave(outer);
}

// Resources are not Boolean values: only allow them as conjuncts in
// contracts and invariants, never in pure calls or under negation/old.
void SpecChecker::resource(SpecNode& node, bool outputs)
{
    auto& args = node.children;
    if (outputs && node.kind == "exists") {
        // Only leading existentials are lifted to method outputs.
        auto outer = depth();
        for (size_t i = 0; i + 1 < args.size(); ++i) bind(args[i], Origin::Quantified, declaredType(args[i]));
        resource(args.back(), true);
        leave(outer);
    } else if (node.kind == "binary" && node.value == "&&") {
        resource(args[0]);
        resource(args[1]);
    } else if (node.kind == "call" && args[0].kind == "select" &&
        args[0].children.front().kind != "type" && model->imported &&
        (checkingModel || args[0].value == model->predicates.front().name)) {
        if (args.size() != 2) fail(node, "expected a single predicate argument");
        auto callee = std::move(args.front());
        args.front() = std::move(callee.children.front());
        auto& receiver = args.front();
        const auto& target = predicate ? model->predicates.back() : model->predicates.front();
        if (predicate) {
            if (predicate == &target || member(receiver).compare(0, 6, "Array<") != 0) {
                fail(node, "expected an embedded struct predicate");
            }
        } else {
            const auto* binding = receiver.kind == "ref" ? lookup(receiver.value) : nullptr;
            const bool result = receiver.kind == "ref" && receiver.value == "result" && current->result == model->type;
            if (!result && (!binding || binding->type != model->type)) fail(receiver, "expected a modeled receiver");
            check(receiver, "Ref");
        }
        if (callee.value != target.name) fail(callee, "unknown predicate '" + callee.value + "'");
        check(args[1], predicate ? fields.at("contents") : stateType);
        node.kind = "predicate";
        node.value = target.name;
    } else if (node.kind == "call" && args[0].kind == "ref" && args[0].value == "acc") {
        if (lookup("acc") || args.size() != 2) fail(node, "expected acc(receiver.field)");
        if (predicate && predicate == &model->predicates.front()) {
            member(args[1]);
            node.kind = "own";
        } else {
            check(args[1]);
            if (args[1].kind != "field" && args[1].kind != "resultField" && args[1].kind != "storage") {
                fail(node, "expected acc(receiver.field)");
            }
            node.kind = "acc";
        }
        args.erase(args.begin());
    } else {
        check(node, "Bool");
        return;
    }
    node.type = "Bool";
}

void SpecChecker::checkClause(SpecNode& node)
{
    if (node.kind == "proof") proof(node);
    else if (node.kind == "decreases") {
        for (auto& measure : node.children) check(measure, "Int");
    } else if (model && !definition && !boundMember && (macro->name == "Requires" || macro->name == "Ensures" ||
        macro->name == "Invariant")) {
        resource(node, macro->name == "Ensures");
    } else check(node, "Bool");
}

Json SpecChecker::clause(const Macro& annotation)
{
    macro = &annotation;
    auto node = parseSpec(annotation);
    checkClause(node);
    return encode(node);
}

Json SpecChecker::modelContracts(const Model& external)
{
    model = &external;
    checkingModel = true;
    Json declarations = Json::array();
    Json intrinsics = Json::array();
    for (const auto& field : model->fields) {
        Macro location{"Model", field.name, 1, 1};
        macro = &location;
        SpecNode node{"field", field.name, {}, 0, field.type};
        auto type = declaredType(node);
        if (!fields.emplace(field.name, type).second) fail(node, "duplicate ghost field");
        declarations.push_back({{"name", field.name}, {"type", field.type}});
    }
    Json associated;
    if (external.imported) {
        // Check the concrete observation in isolation. Its parameter has the
        // representation type here only, never in the client's environment.
        const auto& a = external.associated;
        macro = &a.body;
        if (a.representation != external.fields.front().type) fail({}, "expected matching state representation");
        PureSignature implementation;
        definition = &implementation;
        SpecNode param{"binder", a.parameter, {}, 0, a.representation};
        bind(param, Origin::Parameter, declaredType(param));
        auto body = parseSpec(*macro);
        check(body, fields.at("contents"));
        definition = nullptr;
        scope.clear();
        associated = {{"interface", a.interfaceName}, {"name", a.name}, {"representation", a.representation},
            {"observation", a.observation}, {"parameter", encode(param)}, {"body", encode(body)}};
        stateType = external.type + "." + a.name;
    }
    Json predicates = Json::array();
    for (const auto& pred : model->predicates) {
        inMember = &pred == &model->predicates.front();
        predicate = &pred;
        macro = &pred.body;
        SpecNode param{"binder", pred.param.name, {}, 0, pred.param.type};
        if (param.value == "this" || param.type != (inMember ? stateType : model->fields.front().type)) {
            fail(param, "invalid state parameter");
        }
        bind(param, Origin::Parameter, declaredType(param));
        auto body = parseSpec(*macro);
        resource(body);
        Json members = Json::array();
        for (const auto& field : pred.fields) members.push_back({{"name", field.name}, {"type", field.type}});
        predicates.push_back({{"owner", pred.owner}, {"name", pred.name}, {"param", encode(param)},
            {"fields", std::move(members)}, {"body", encode(body)}});
        scope.clear();
        predicate = nullptr;
    }
    inMember = external.imported;
    memberContracts.resize(model->intrinsics.size());
    for (size_t i = 0; i < model->intrinsics.size(); ++i) {
        const auto& intrinsic = model->intrinsics[i];
        boundMember = intrinsic.member == "operator" || intrinsic.member == "method" ? &intrinsic : nullptr;
        current = &memberContracts[i];
        current->result = logical(intrinsic.result);
        Json params = Json::array();
        for (const auto& p : intrinsic.params) {
            if (lookup(p.name) || p.name == "result" || p.name == "old" || p.name == "_") {
                throw std::runtime_error("invalid model parameter: " + p.name);
            }
            scope.push_back({p.name, logical(p.type), nextId++, Origin::Parameter});
            params.push_back({{"id", scope.back().id}, {"name", p.name}, {"type", p.type}});
        }
        auto annotations = finishContract(intrinsic.contracts);
        if (!external.imported && !current->outputs.empty()) {
            throw std::runtime_error("package intrinsics cannot declare outputs");
        }
        intrinsics.push_back({{"name", intrinsic.name}, {"params", std::move(params)}, {"returnType", intrinsic.result},
            {"annotations", std::move(annotations)}});
        if (external.imported) intrinsics.back()["member"] = intrinsic.member;
        scope.clear();
    }
    current = nullptr;
    macro = nullptr;
    inMember = false;
    boundMember = nullptr;
    Json result = {{"package", model->package}, {"name", model->name}, {"type", model->type},
        {"fields", std::move(declarations)}, {"intrinsics", std::move(intrinsics)}};
    if (external.imported) {
        result["clientPackage"] = external.clientPackage;
        result["associated"] = std::move(associated);
        result["predicates"] = std::move(predicates);
        if (!external.typeParameter.empty()) {
            result["typeParameter"] = external.typeParameter;
            Json observations = Json::array();
            for (const auto& op : external.bound.observations) {
                observations.push_back({{"name", op.name}, {"type", op.type}});
            }
            result["bound"] = {{"name", external.bound.name}, {"observations", std::move(observations)}};
        }
    }
    checkingModel = false;
    return result;
}

Json SpecChecker::pureFunctions(const std::vector<PureSource>& declarations)
{
    // Resolve only direct calls to this closed set. Check every definition,
    // including forward and mutually recursive targets, even when unused.
    std::vector<SpecNode> functions;
    functions.reserve(declarations.size());
    for (const auto& source : declarations) {
        macro = &source.declaration;
        auto& fn = functions.emplace_back(parseSpec(*macro));
        if (fn.value == "_" || fn.value == "old" || fn.value == "result" || fn.value == "acc" ||
            fn.value == "perm" || fn.value == "div" || fn.value == "mod") {
            fail(fn, "reserved @Pure name '" + fn.value + "'");
        }
        auto [it, unique] = pure.try_emplace(fn.value);
        if (!unique) fail(fn, "duplicate @Pure function '" + fn.value + "'");
        auto& signature = it->second;
        if (fn.children.back().kind == "typeParameter") {
            if (!model || fn.children.back().value != model->typeParameter) {
                fail(fn, "expected the client's type parameter");
            }
            if (fn.children.back().type != model->bound.name) fail(fn, "expected the client's interface bound");
            signature.generic = true;
            fn.children.pop_back();
        }
        definition = &signature;
        signature.result = declaredType(fn);
        for (size_t i = 0; i + 2 < fn.children.size(); ++i) {
            signature.params.push_back(declaredType(fn.children[i]));
        }
    }

    Json result = Json::array();
    for (size_t i = 0; i < functions.size(); ++i) {
        auto& fn = functions[i];
        const auto& source = declarations[i];
        macro = &source.declaration;
        definition = &pure.at(fn.value);
        scope.clear();
        Json params = Json::array();
        for (size_t j = 0; j < definition->params.size(); ++j) {
            auto& param = fn.children[j];
            bind(param, Origin::Parameter, definition->params[j]);
            params.push_back(encode(param));
        }
        Json annotations = Json::array();
        bool measure = false;
        auto contract = [&](const std::string& name, SpecNode& tree) {
            if (name == "Decreases") {
                if (measure) fail(tree, "duplicate @Decreases on @Pure");
                measure = true;
            } else if (name != "Requires" && name != "Ensures") {
                fail(tree, "unexpected contract on @Pure");
            }
            purePostcondition = name == "Ensures";
            checkClause(tree);
            purePostcondition = false;
            annotations.push_back({{"name", name}, {"tree", encode(tree)}});
        };
        for (const auto& annotation : source.contracts) {
            macro = &annotation;
            auto tree = parseSpec(annotation);
            contract(annotation.name, tree);
        }
        macro = &source.declaration;
        for (auto& clause : fn.children.back().children) contract(clause.value, clause.children.front());
        auto& body = fn.children[definition->params.size()];
        check(body, definition->result);
        result.push_back({{"name", fn.value}, {"visibility", source.visibility},
            {"params", std::move(params)}, {"returnType", definition->result},
            {"annotations", std::move(annotations)}, {"body", encode(body)}});
        if (definition->generic) result.back()["typeParameter"] = model->typeParameter;
        if (!macro->agentSite.empty()) result.back()["agentSite"] = macro->agentSite;
    }
    definition = nullptr;
    scope.clear();
    return result;
}

void SpecChecker::beginContract(const Node& fn, const std::string& result)
{
    current = &contracts[&fn];
    current->result = logical(result);
    scope.clear();
}

Json SpecChecker::finishContract(const std::vector<Macro>& macros)
{
    // Given inputs are in scope throughout the contract, regardless of order.
    std::vector<SpecNode> clauses;
    clauses.reserve(macros.size());
    for (const auto& annotation : macros) {
        macro = &annotation;
        auto& node = clauses.emplace_back(parseSpec(annotation));
        if (node.kind == "given") {
            for (auto& param : node.children) {
                if (inMember && param.type == "Seq<" + model->generic + ">") param.type = model->fields.front().type;
                bind(param, Origin::Given, declaredType(param));
            }
        }
    }
    Json list = Json::array();
    for (size_t i = 0; i < macros.size(); ++i) {
        macro = &macros[i];
        auto& node = clauses[i];
        if (node.kind != "given") checkClause(node);
        if (boundMember && macro->name == "Ensures" && node.kind == "binary" && node.value == "=" &&
            node.children.front().kind == "result") {
            boundResults.emplace(boundMember->name, boundMember->result);
        }
        if (macro->name == "Ensures") {
            // Never export a witness from under a guard or a universal.
            for (auto* q = &node; q->kind == "exists"; q = &q->children.back()) {
                for (size_t j = 0; j + 1 < q->children.size(); ++j) {
                    const auto& param = q->children[j];
                    for (const auto& output : current->outputs) {
                        if (output.name == param.value) fail(param, "ambiguous output witness");
                    }
                    current->outputs.push_back({param.value, param.type, param.id, Origin::Witness});
                }
            }
        }
        list.push_back(encodeAnnotation(*macro, encode(node)));
    }
    current->entry = std::move(scope);
    return list;
}

void SpecChecker::beginBody(const Node& fn)
{
    current = &contracts.at(&fn);
    scope = current->entry;
}

Json SpecChecker::witness(const Macro& annotation)
{
    macro = &annotation;
    auto values = parseSpec(annotation);
    for (auto& item : values.children) {
        const auto& outputs = current->outputs;
        auto target = std::find_if(outputs.begin(), outputs.end(), [&](const Symbol& b) {
            return b.name == item.value;
        });
        if (target == outputs.end()) fail(item, "unknown output witness '" + item.value + "'");
        item.id = target->id;
        item.type = target->type;
        item.type = declaredType(item);
        // Output names are targets only, never assumptions or available values.
        check(item.children.front(), item.type);
    }
    return encodeAnnotation(annotation, encode(values));
}

void SpecChecker::checkExits(const Node& fn, Json& body, Json* sites) const
{
    if (!hasOutputs()) return;
    using Outputs = std::unordered_set<int>;
    Outputs outputs;
    for (const auto& output : current->outputs) outputs.insert(output.id);

    // Each output may be assigned at most once per path. Viper checks the
    // postcondition for arbitrary values of any outputs left unassigned.
    auto visit = [&](auto& self, Json& block, Outputs available) -> Outputs {
        for (auto it = block.rbegin(); it != block.rend(); ++it) {
            const auto& kind = it->at("kind");
            if (kind == "assert" || kind == "proof" || kind == "ghost") continue;
            if (it->contains("witnesses")) {
                for (const auto& annotation : it->at("witnesses")) {
                    for (const auto& item : annotation.at("tree").at("children")) {
                        if (!available.erase(item.at("id").get<int>())) reject(fn, "duplicate output witness");
                    }
                }
            }
            if (kind == "if") {
                auto yes = self(self, it->at("then"), available);
                auto no = self(self, it->at("else"), std::move(available));
                if (!sites) return {};
                // A join may fill a slot only if neither arm already wrote it.
                available.clear();
                for (int id : yes) if (no.count(id)) available.insert(id);
            }
            if (sites && it->contains("witnessSite")) {
                auto key = it->at("witnessSite").get<std::string>();
                it->erase("witnessSite");
                if (available.empty()) {
                    sites->erase(key);
                } else {
                    auto& slots = sites->at(key)["outputs"];
                    for (const auto& output : current->outputs) {
                        if (available.count(output.id)) slots[output.name] = output.type;
                    }
                }
            }
            return available;
        }
        reject(fn, "missing result for output witness");
    };
    visit(visit, body, std::move(outputs));
}

Json SpecChecker::call(const Node& call, const Node& callee, const std::vector<Macro>& macros, Json* site)
{
    return evidence(call, contracts.at(&callee), macros, site);
}

Json SpecChecker::memberCall(const Node& call, size_t index, const std::vector<Macro>& macros, Json* site)
{
    return evidence(call, memberContracts.at(index), macros, site);
}

Json SpecChecker::evidence(const Node& call, const Contract& contract, const std::vector<Macro>& macros, Json* site)
{
    Json list = Json::array();
    // Only inspection of an editable call can defer its missing evidence.
    if (site) {
        for (const auto& param : contract.entry) {
            if (param.origin == Origin::Given) (*site)["inputs"][param.name] = param.type;
        }
        for (const auto& output : contract.outputs) (*site)["outputs"][output.name] = output.type;
        return list;
    }
    std::unordered_set<int> supplied;
    SpecNode evidence;
    if (!macros.empty()) {
        macro = &macros.front();
        evidence = parseSpec(*macro);
        for (auto& item : evidence.children) {
            bool input = item.kind == "input";
            const auto& params = input ? contract.entry : contract.outputs;
            auto formal = std::find_if(params.begin(), params.end(), [&](const Symbol& symbol) {
                return symbol.name == item.value && symbol.origin != Origin::Parameter;
            });
            if (formal == params.end()) {
                std::string names;
                for (const auto& param : params) {
                    if (param.origin == Origin::Parameter) continue;
                    if (!names.empty()) names += ", ";
                    names += param.name;
                }
                fail(item, "unknown " + item.kind + " '" + item.value + "'; callee " +
                    (input ? "inputs: " : "outputs: ") + (names.empty() ? "none" : names));
            }
            if (!supplied.insert(formal->id).second) fail(item, "duplicate evidence for '" + item.value + "'");
            item.id = formal->id;
            auto& value = item.children.front();
            if (input) {
                item.type = formal->type;
                check(value, item.type);
            } else {
                value.type = formal->type;
                item.type = declaredType(value);
            }
        }
        // Binds become visible only after all inputs have been evaluated.
        for (auto& item : evidence.children) {
            if (item.kind == "bind") bind(item.children.front(), Origin::Witness, item.type);
        }
        list.push_back(encodeAnnotation(*macro, encode(evidence)));
    }
    for (const auto& param : contract.entry) {
        if (param.origin == Origin::Given && !supplied.count(param.id)) {
            reject(call, ("missing ghost input '" + param.name + "' of type " + param.type).c_str());
        }
    }
    return list;
}
} // namespace fcj
