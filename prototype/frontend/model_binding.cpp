#include "model_binding.h"

#include "cangjie/AST/Node.h"
#include "cangjie/AST/ReferenceType.h"

#include <algorithm>
#include <iterator>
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

bool isParameter(const Ty& ty, const Decl& binder)
{
    return ty.kind == TypeKind::TYPE_GENERICS && static_cast<const GenericsTy&>(ty).decl.get() == &binder;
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
                if (ty.name != model.name || ty.typeArgs.size() != 1) continue;
                if (model.imported ? ty.IsClass() && static_cast<const ClassTy&>(ty).declPtr->fullPackageName == model.package
                                   : ty.IsBuiltin() && IsReferenceType(ty)) {
                    return ty;
                }
            }
        }
    }
    reject(file, "no parameter of the resolved @Model type");
}

// Ghost declarations are erased, but the implementing class must still
// inherit the very same interface applied to its own type parameter.
void bindInterface(const ClassDecl& owner, const Model& model)
{
    for (const auto& base : owner.inheritedTypes) {
        const auto& ty = *base->GetTy();
        if (!ty.IsInterface()) continue;
        const auto& decl = *static_cast<const InterfaceTy&>(ty).declPtr;
        if (decl.fullPackageName != model.package || decl.identifier.Val() != model.associated.interfaceName) continue;
        if (decl.TestAttr(Attribute::PUBLIC) && decl.generic && decl.generic->typeParameters.size() == 1 &&
            decl.generic->genericConstraints.empty() && ty.typeArgs.size() == 1 &&
            isParameter(*ty.typeArgs.front(), *owner.generic->typeParameters.front())) {
            return;
        }
    }
    reject(owner, "no matching inherited interface in compiled module");
}

// The .cjo carries instance fields even when they aren't public. Check the
// generic declaration, not just the spelling in the annotated source.
const StructDecl* bindPredicate(const Decl& owner, const Predicate& predicate)
{
    const bool outer = owner.astKind == ASTKind::CLASS_DECL;
    const StructDecl* array = nullptr;
    size_t matched = 0;
    for (const auto& member : owner.GetMemberDecls()) {
        if (member->astKind != ASTKind::VAR_DECL || member->TestAttr(Attribute::STATIC)) continue;
        const auto& field = static_cast<const VarDecl&>(*member);
        const auto& ty = *field.GetTy();
        // Locate std.core.Array independently of which fields the predicate reads.
        if (outer && ty.IsStructArray()) array = static_cast<const StructTy&>(ty).declPtr.get();
        auto expected = std::find_if(predicate.fields.begin(), predicate.fields.end(), [&](const Parameter& p) {
            return p.name == field.identifier.Val();
        });
        if (expected == predicate.fields.end()) continue;
        const bool matches = expected->type == "Int64" ? ty.kind == TypeKind::TYPE_INT64 :
            (outer ? ty.IsStructArray() : ty.IsArray()) && ty.typeArgs.size() == 1 &&
            isParameter(*ty.typeArgs.front(), *owner.generic->typeParameters.front());
        if (!matches || field.isConst || field.isVar != outer) {
            reject(field, "no matching @Predicate field in compiled module");
        }
        ++matched;
    }
    if (matched != predicate.fields.size()) {
        throw std::runtime_error("no matching @Predicate field in compiled module for " + predicate.owner);
    }
    return array;
}

// Only the resolved upper bound itself can supply these declarations, not
// an inherited interface or an extension with the same member spelling.
const Decl& bindBound(const Generic& generic, const Decl& binder, const std::string& name)
{
    constexpr auto boundError = "expected exactly where T <: std.core.B<T> for the contracted interface";
    if (generic.genericConstraints.size() != 1) reject(generic, boundError);
    const auto& constraint = *generic.genericConstraints.front();
    if (constraint.isImplicitlyIntroduced || !isParameter(*constraint.type->GetTy(), binder) ||
        constraint.upperBounds.size() != 1) reject(constraint, boundError);
    const auto& bound = *constraint.upperBounds.front()->GetTy();
    if (!bound.IsInterface() || bound.typeArgs.size() != 1 || !isParameter(*bound.typeArgs.front(), binder)) {
        reject(constraint, boundError);
    }
    const Decl& owner = *static_cast<const InterfaceTy&>(bound).declPtr;
    if (owner.fullPackageName != "std.core" || owner.identifier.Val() != name ||
        !owner.TestAttr(Attribute::PUBLIC) || !owner.generic || owner.generic->typeParameters.size() != 1 ||
        !owner.generic->genericConstraints.empty()) reject(constraint, boundError);
    return owner;
}

// Resolve the enum once, even when it occurs only in erased observations.
// A nullary case is a VarDecl in the imported AST, not a FuncDecl.
const Decl& bindOrdering(const Decl& bound)
{
    constexpr auto error = "expected std.core.Ordering with exactly the nullary cases LT, GT and EQ";
    for (const auto& file : bound.curFile->curPackage->files) {
        for (const auto& decl : file->decls) {
            if (decl->astKind != ASTKind::ENUM_DECL || decl->identifier.Val() != "Ordering") continue;
            const auto& type = static_cast<const EnumDecl&>(*decl);
            if (type.fullPackageName != "std.core" || !type.TestAttr(Attribute::PUBLIC) || type.generic ||
                type.hasArguments || type.hasEllipsis || type.constructors.size() != 3) reject(type, error);
            for (const auto* name : {"LT", "GT", "EQ"}) {
                if (std::none_of(type.constructors.begin(), type.constructors.end(), [&](const auto& ctor) {
                    return ctor->astKind == ASTKind::VAR_DECL && ctor->identifier.Val() == name;
                })) reject(type, error);
            }
            return type;
        }
    }
    reject(bound, error);
}

bool isOrdering(const Ty& ty, const Decl* ordering)
{
    return ordering && ty.IsEnum() && ty.typeArgs.empty() && static_cast<const EnumTy&>(ty).declPtr.get() == ordering;
}

bool boundMember(const Intrinsic& spec)
{
    return spec.member == "operator" || spec.member == "method";
}

bool matchesMember(const Decl& decl, const Intrinsic& spec, const Model& model, const Decl& binder, const Decl* ordering)
{
    if (decl.identifier.Val() != spec.name || !decl.TestAttr(Attribute::PUBLIC) || decl.TestAttr(Attribute::STATIC)) {
        return false;
    }
    auto matches = [&](const Ty& ty, const std::string& expected) {
        if (ty.kind == TypeKind::TYPE_GENERICS) {
            return isParameter(ty, binder) && expected == model.generic;
        }
        if (ty.kind == TypeKind::TYPE_UNIT) return expected == "Unit";
        if (expected == "Ordering") return isOrdering(ty, ordering);
        const auto* name = scalar(ty.kind);
        return name && expected == name;
    };
    if (spec.member == "property") {
        if (decl.astKind != ASTKind::PROP_DECL) return false;
        const auto& prop = static_cast<const PropDecl&>(decl);
        return prop.getters.size() == 1 && prop.setters.empty() && matches(*prop.GetTy(), spec.result);
    }
    if (decl.astKind != ASTKind::FUNC_DECL || decl.TestAttr(Attribute::OPERATOR) != (spec.member != "method")) {
        return false;
    }
    const auto& fn = static_cast<const FuncDecl&>(decl);
    if (boundMember(spec) && (fn.isConst || fn.TestAttr(Attribute::MUT) || fn.TestAttr(Attribute::CONSTRUCTOR))) {
        return false;
    }
    const auto& body = *fn.funcBody;
    if (body.generic || body.paramLists.size() != 1 || body.paramLists.front()->hasVariableLenArg) return false;
    const auto& params = body.paramLists.front()->params;
    if (params.size() + 1 != spec.params.size()) return false;
    for (size_t i = 0; i < params.size(); ++i) {
        const auto& param = *params[i];
        const auto& expected = spec.params[i + 1];
        if (param.isNamedParam != (spec.member == "indexSet" && i == 1) || param.assignment ||
            param.identifier.Val() != expected.name ||
            !matches(*param.GetTy(), expected.type)) return false;
    }
    return matches(*static_cast<const FuncTy&>(*decl.GetTy()).retTy, spec.result);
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
    const auto& binder = *body.generic->typeParameters.front();
    auto scalarMatches = [&](const Ty& ty, const std::string& expected) {
        if (isParameter(ty, binder)) return expected == model.generic;
        const auto* name = scalar(ty.kind);
        return name && expected == name;
    };
    auto modeled = [&](const Ty& ty) {
        return ty.kind == instance.kind && ty.name == instance.name && ty.typeArgs.size() == 1 &&
            isParameter(*ty.typeArgs.front(), binder);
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

namespace {
std::vector<const FuncDecl*> packageFunctions(const File& file, const Model& model)
{
    if (file.curPackage->fullPackageName != model.package) reject(file, "@Model package mismatch");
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
    return found;
}
} // namespace

ModelBinding::ModelBinding(const File& file, Model& model) : model(model)
{
    if (model.name.empty()) return;
    instance = &findInstance(file, model);
    const auto& element = *instance->typeArgs.front();
    const auto* argument = scalar(element.kind);
    const Decl* bound = nullptr;
    if (!argument) {
        if (!model.imported || model.package != "std.collection" || model.name != "ArrayList" ||
            element.kind != TypeKind::TYPE_GENERICS) reject(file, "expected a scalar model type argument");
        if (file.decls.size() != 1) reject(file, "expected one executable function in a generic client");
        const auto& fn = static_cast<const FuncDecl&>(*file.decls.front());
        const auto& generic = fn.funcBody->generic;
        if (!generic || generic->typeParameters.size() != 1 ||
            !isParameter(element, *generic->typeParameters.front())) reject(fn, "expected one ArrayList type parameter");
        parameter = &*generic->typeParameters.front();
        const auto& name = nameOf(*parameter);
        constexpr std::string_view reserved[] = {"Int", "Int8", "Int16", "Int32", "Int64", "IntNative",
            "UInt8", "UInt16", "UInt32", "UInt64", "UIntNative", "Bool", "String", "Seq", "Unit", "Ref",
            "Array", "RawArray", "Ordering"};
        if (model.generic == "Ordering" || model.bound.generic == "Ordering" ||
            name == model.name || name == model.associated.interfaceName || name == model.bound.name ||
            std::find(std::begin(reserved), std::end(reserved), name) != std::end(reserved)) {
            reject(*parameter, "reserved type parameter name");
        }
        bound = &bindBound(*generic, *parameter, model.bound.name);
        ordering = &bindOrdering(*bound);
        model.typeParameter = name;
        argument = model.typeParameter.c_str();
    } else if (!model.bound.name.empty()) {
        reject(file, "expected the bound type parameter as the ArrayList element");
    }
    if (model.imported) {
        const auto& owner = *static_cast<const ClassTy&>(*instance).declPtr;
        if (owner.IsOpen() || !owner.TestAttr(Attribute::PUBLIC) || !owner.generic ||
            owner.generic->typeParameters.size() != 1 || !owner.generic->genericConstraints.empty()) {
            reject(file, "expected a closed public class with one unconstrained type parameter");
        }
        bindInterface(owner, model);
        const auto* storage = bindPredicate(owner, model.predicates.front());
        if (!storage || !storage->TestAttr(Attribute::PUBLIC) || !storage->generic ||
            storage->generic->typeParameters.size() != 1 || !storage->generic->genericConstraints.empty()) {
            reject(file, "expected std.core.Array with one unconstrained type parameter");
        }
        bindPredicate(*storage, model.predicates.back());
        for (size_t i = 0; i < model.intrinsics.size(); ++i) {
            const auto& spec = model.intrinsics[i];
            const Decl& declaringType = boundMember(spec) ? *bound : static_cast<const Decl&>(owner);
            const Decl* found = nullptr;
            for (const auto& decl : declaringType.GetMemberDecls()) {
                if (!matchesMember(*decl, spec, model, *declaringType.generic->typeParameters.front(), ordering)) continue;
                if (found) reject(file, "ambiguous contracted member");
                found = &*decl;
            }
            if (!found) throw std::runtime_error("no matching member signature: " + declaringType.fullPackageName + "." +
                declaringType.identifier.Val() + "." + spec.name + " (" + spec.member + ")");
            if (!targets.emplace(found, i).second) reject(file, "duplicate member contract");
        }
    } else {
        const auto found = packageFunctions(file, model);
        for (size_t i = 0; i < found.size(); ++i) {
            const auto& spec = model.intrinsics[i];
            if (!found[i] || !matches(*found[i], spec, model, *instance)) {
                throw std::runtime_error("no matching @Intrinsic signature: " + model.package + "." + spec.name);
            }
            targets.emplace(found[i], i);
        }
    }
    model.type = instance->name + "<" + argument + ">";
    auto specialize = [&](std::string& type) {
        // Types are canonical, with a single leaf (including nested Seq<T>).
        const auto start = type.find_last_of('<') + 1;
        if (type.compare(start, type.find('>', start) - start, model.generic) == 0) {
            type.replace(start, model.generic.size(), argument);
        }
    };
    if (model.imported) specialize(model.associated.representation);
    for (auto& observation : model.bound.observations) specialize(observation.type);
    for (auto& field : model.fields) specialize(field.type);
    for (auto& predicate : model.predicates) {
        specialize(predicate.param.type);
        for (auto& field : predicate.fields) specialize(field.type);
    }
    for (auto& spec : model.intrinsics) {
        for (auto& param : spec.params) specialize(param.type);
        specialize(spec.result);
    }
}

bool ModelBinding::isInstance(const Ty& ty) const
{
    if (!parameter) return instance && *instance == ty;
    return ty.IsClass() && static_cast<const ClassTy&>(ty).declPtr == static_cast<const ClassTy&>(*instance).declPtr &&
        ty.typeArgs.size() == 1 && isParameter(*ty.typeArgs.front(), *parameter);
}

const char* ModelBinding::valueType(const Node& node) const
{
    if (node.TyKind() == TypeKind::TYPE_UNIT) return "Unit";
    if (parameter && isParameter(*node.GetTy(), *parameter)) return model.typeParameter.c_str();
    if (isOrdering(*node.GetTy(), ordering)) return "Ordering";
    if (isInstance(*node.GetTy())) return model.type.c_str();
    return scalarType(node);
}

BoundCall ModelBinding::boundCall(const Expr& expr, const char* op) const
{
    const auto* uncontracted = op ? "overloaded binary operator has no matching source contract on the resolved bound" :
        "method has no matching source contract on the resolved bound";
    // Sema moves both operands of an overloaded operator into a member
    // call. Use the same resolved target and argument checks for both forms.
    const Expr* selected = &expr;
    if (op) selected = expr.desugarExpr.get();
    if (!parameter || !selected || selected->astKind != ASTKind::CALL_EXPR) reject(expr, uncontracted);
    const auto& call = static_cast<const CallExpr&>(*selected);
    const auto it = targets.find(call.resolvedFunction.get());
    if (it == targets.end()) reject(expr, uncontracted);
    const auto& spec = model.intrinsics[it->second];
    if (op ? (spec.member != "operator" || spec.name != op) : spec.member != "method") reject(expr, uncontracted);
    if (call.callKind != CallKind::CALL_DECLARED_FUNCTION || call.desugarExpr ||
        !call.baseFunc || call.baseFunc->astKind != ASTKind::MEMBER_ACCESS || call.baseFunc->desugarExpr ||
        call.args.size() != 1 || !call.defaultArgs.empty()) {
        reject(expr, "expected a direct call to the bound member");
    }
    const auto& receiver = *static_cast<const MemberAccess&>(*call.baseFunc).baseExpr;
    const auto& arg = *call.args.front();
    if (arg.withInout || !arg.name.Val().empty() || !isParameter(*receiver.GetTy(), *parameter) ||
        !isParameter(*arg.expr->GetTy(), *parameter)) reject(expr, "expected two operands of the type parameter");
    if (spec.result != valueType(call) || (op && spec.result != valueType(expr))) {
        reject(expr, "bound member result type mismatch");
    }
    return {receiver, *arg.expr, it->second};
}

size_t ModelBinding::intrinsic(const CallExpr& call) const
{
    auto it = targets.find(call.resolvedFunction.get());
    if (model.imported || call.callKind != CallKind::CALL_INTRINSIC_FUNCTION || it == targets.end()) {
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

size_t ModelBinding::member(const Expr& expr, const Decl* target, const Expr& receiver, const CallExpr* call) const
{
    const auto it = targets.find(target);
    if (!model.imported || it == targets.end() || !isInstance(*receiver.GetTy())) {
        reject(expr, "no source contract for the resolved member");
    }
    const auto& spec = model.intrinsics[it->second];
    const auto kind = !call ? "property" : expr.astKind == ASTKind::ASSIGN_EXPR ? "indexSet" : "indexGet";
    if (spec.member != kind || spec.result != valueType(expr)) reject(expr, "member signature mismatch");
    if (call) {
        if (call->args.size() + 1 != spec.params.size() || !call->defaultArgs.empty() || call->desugarExpr) {
            reject(expr, "expected a direct index operator");
        }
        for (size_t i = 0; i < call->args.size(); ++i) {
            const auto& arg = *call->args[i];
            if (arg.withInout || arg.name.Val() != (i == 1 ? "value" : "") ||
                valueType(*arg.expr) != spec.params[i + 1].type) reject(arg, "member argument mismatch");
        }
    }
    return it->second;
}
} // namespace fcj
