#include "model_binding.h"

#include "cangjie/AST/Node.h"
#include "cangjie/AST/ReferenceType.h"

#include <stdexcept>
#include <string_view>

namespace fcj {
using namespace Cangjie;
using namespace Cangjie::AST;

namespace {
const char* scalar(TypeKind kind)
{
    switch (kind) {
        case TypeKind::TYPE_INT64: return "Int64";
        case TypeKind::TYPE_BOOLEAN: return "Bool";
        default: return nullptr;
    }
}

// Without constructors, a modeled object originates at a client parameter.
// A function can pass that reference on, including through its result.
const Ty& findInstance(const File& file, const Model& model)
{
    for (const auto& decl : file.decls) {
        if (decl->astKind != ASTKind::FUNC_DECL) continue;
        const auto& fn = static_cast<const FuncDecl&>(*decl);
        for (const auto& list : fn.funcBody->paramLists) {
            for (const auto& param : list->params) {
                const auto& ty = *param->GetTy();
                if (ty.IsBuiltin() && IsReferenceType(ty) && ty.name == model.name && ty.typeArgs.size() == 1) {
                    if (!scalar(ty.typeArgs.front()->kind)) reject(*param, "expected a scalar model type argument");
                    return ty;
                }
            }
        }
    }
    reject(file, "no parameter of the resolved @Model type");
}

// Compare the generic declaration before specialization. In particular a
// concrete parameter must not masquerade as the type variable (or vice versa)
// just because the two coincide for this client.
bool matches(const FuncDecl& fn, const Intrinsic& spec, const Model& model, const Ty& instance)
{
    const auto& body = *fn.funcBody;
    if (!fn.TestAttr(Attribute::INTRINSIC) || fn.fullPackageName != model.package ||
        !body.generic || body.generic->typeParameters.size() != 1 || !body.generic->genericConstraints.empty() ||
        body.paramLists.size() != 1 || body.paramLists.front()->hasVariableLenArg) return false;
    const auto& params = body.paramLists.front()->params;
    if (params.size() != spec.params.size()) return false;
    const auto* binder = &*body.generic->typeParameters.front();
    auto variable = [&](const Ty& ty) {
        return ty.kind == TypeKind::TYPE_GENERICS && static_cast<const GenericsTy&>(ty).decl.get() == binder;
    };
    auto scalarMatches = [&](const Ty& ty, const std::string& expected) {
        if (variable(ty)) return expected == model.generic;
        const auto* name = scalar(ty.kind);
        return name && expected == name;
    };
    auto modeled = [&](const Ty& ty) {
        return ty.kind == instance.kind && ty.name == instance.name && ty.typeArgs.size() == 1 &&
            variable(*ty.typeArgs.front());
    };
    bool usesModel = false;
    for (size_t i = 0; i < params.size(); ++i) {
        const auto& param = *params[i];
        const auto& expected = spec.params[i];
        if (param.isNamedParam || param.assignment || param.identifier.Val() != expected.name) return false;
        const auto& ty = *param.GetTy();
        if (modeled(ty)) {
            if (expected.type != model.name + "<" + model.generic + ">") return false;
            usesModel = true;
        } else if (!scalarMatches(ty, expected.type)) return false;
    }
    const auto& result = *static_cast<const FuncTy&>(*fn.GetTy()).retTy;
    if (!usesModel) return false;
    if (modeled(result)) return spec.result == model.name + "<" + model.generic + ">";
    return result.kind == TypeKind::TYPE_UNIT ? spec.result == "Unit" : scalarMatches(result, spec.result);
}
} // namespace

const char* scalarType(const Node& node)
{
    if (auto* type = scalar(node.TyKind())) return type;
    reject(node, "expected Int64 or Bool");
}

ModelBinding::ModelBinding(const File& file, Model& model) : model(model)
{
    if (model.name.empty()) return;
    if (file.curPackage->fullPackageName != model.package) reject(file, "@Model package mismatch");
    instance = &findInstance(file, model);
    std::unordered_map<std::string_view, size_t> names;
    for (size_t i = 0; i < model.intrinsics.size(); ++i) {
        if (!names.emplace(model.intrinsics[i].name, i).second) reject(file, "duplicate @Intrinsic model");
    }
    std::vector<const FuncDecl*> found(names.size());
    for (const auto& source : file.curPackage->files) {
        for (const auto& decl : source->decls) {
            auto it = names.find(decl->identifier.Val());
            if (it == names.end()) continue;
            if (&*source == &file || decl->astKind != ASTKind::FUNC_DECL || found[it->second]) {
                reject(*decl, "ambiguous or shadowed @Intrinsic declaration");
            }
            found[it->second] = &static_cast<const FuncDecl&>(*decl);
        }
    }
    const auto* argument = scalar(instance->typeArgs.front()->kind);
    model.type = instance->name + "<" + argument + ">";
    auto specialize = [&](std::string& type) {
        // Types are canonical, with a single leaf (including nested Seq<T>).
        const auto start = type.find_last_of('<') + 1;
        if (type.compare(start, type.find('>', start) - start, model.generic) == 0) {
            type.replace(start, model.generic.size(), argument);
        }
    };
    for (auto& field : model.fields) specialize(field.type);
    for (size_t i = 0; i < found.size(); ++i) {
        auto& spec = model.intrinsics[i];
        if (!found[i] || !matches(*found[i], spec, model, *instance)) {
            throw std::runtime_error("no matching @Intrinsic signature: " + model.package + "." + spec.name);
        }
        targets.emplace(found[i], i);
        for (auto& param : spec.params) specialize(param.type);
        specialize(spec.result);
    }
}

const char* ModelBinding::valueType(const Node& node) const
{
    if (node.TyKind() == TypeKind::TYPE_UNIT) return "Unit";
    if (instance && *instance == *node.GetTy()) return model.type.c_str();
    return scalarType(node);
}

size_t ModelBinding::intrinsic(const CallExpr& call) const
{
    auto it = targets.find(call.resolvedFunction.get());
    if (call.callKind != CallKind::CALL_INTRINSIC_FUNCTION || it == targets.end()) {
        reject(call, "no @Intrinsic contract for the resolved function");
    }
    const auto& spec = model.intrinsics[it->second];
    if (spec.params.size() != call.args.size() || spec.result != valueType(call)) {
        reject(call, "@Intrinsic signature mismatch");
    }
    for (size_t i = 0; i < call.args.size(); ++i) {
        if (spec.params[i].type != valueType(*call.args[i]->expr)) reject(*call.args[i], "@Intrinsic argument mismatch");
    }
    return it->second;
}
} // namespace fcj
