#include "model_binding.h"

#include "cangjie/AST/Walker.h"
#include "cangjie/Basic/Utils.h"
#include "cangjie/Lex/Lexer.h"
#include "cangjie/Parse/Parser.h"
#include "cangjie/Utils/FileUtil.h"

#include <algorithm>
#include <filesystem>
#include <iostream>
#include <stdexcept>
#include <string_view>
#include <utility>

namespace fcj {
using namespace Cangjie;

namespace {
// Model fields and package intrinsic contracts are not declarations to add to Sema.
struct ModelParser {
    const std::string& path;
    SourceManager& sources;
    Lexer& lexer;
    Token token{TokenKind::END};
    Position previousEnd{};

    [[noreturn]] void error(const std::string& message) const
    {
        const auto& pos = token.Begin();
        throw std::runtime_error(path + ':' + std::to_string(pos.line) + ':' + std::to_string(pos.column) +
            ": invalid external model: " + message);
    }

    void advance()
    {
        previousEnd = token.End();
        do {
            token = lexer.Next();
        } while (token.kind == TokenKind::NL || token.kind == TokenKind::COMMENT);
        if (token.kind == TokenKind::ILLEGAL) error("invalid token");
    }

    bool take(TokenKind kind)
    {
        if (token.kind != kind) return false;
        advance();
        return true;
    }

    void expect(TokenKind kind)
    {
        if (!take(kind)) error("expected '" + std::string(TOKENS[static_cast<unsigned>(kind)]) + "'");
    }

    std::string identifier()
    {
        if (token.kind != TokenKind::IDENTIFIER) {
            const auto& keywords = GetContextualKeyword();
            if (std::find(keywords.begin(), keywords.end(), token.kind) == keywords.end()) error("expected identifier");
        }
        if (token.Value().front() == '`') error("expected unquoted identifier");
        auto name = token.Value();
        advance();
        return name;
    }

    std::string typeName()
    {
        std::string type;
        size_t depth = 0;
        for (;;) {
            // Primitive type spellings are keywords in the SDK token stream.
            if (token.kind >= TokenKind::INT8 && token.kind <= TokenKind::UNIT) {
                type += token.Value();
                advance();
                break;
            }
            type += identifier();
            if (!take(TokenKind::LT)) break;
            type += '<';
            ++depth;
        }
        for (; depth; --depth) {
            expect(TokenKind::GT);
            type += '>';
        }
        return type;
    }

    Macro contract(std::string name)
    {
        if (name != "Requires" && name != "Ensures") error("expected @Requires or @Ensures");
        const auto start = token.End();
        expect(TokenKind::LSQUARE);
        if (token.kind == TokenKind::RSQUARE) error("empty contract");
        // Count only SDK bracket tokens, preserving strings, comments and all
        // trivia in the original slice passed to the specification parser.
        size_t depth = 1;
        for (;; advance()) {
            if (token.kind == TokenKind::END) error("unterminated contract");
            if (token.kind == TokenKind::LSQUARE) ++depth;
            if (token.kind == TokenKind::RSQUARE && --depth == 0) break;
        }
        const auto end = token.Begin();
        advance();
        return {std::move(name), sources.GetContentBetween(start, end), start.line, start.column};
    }

    void annotation(const char* name)
    {
        expect(TokenKind::AT);
        if (token.kind != TokenKind::IDENTIFIER || token != name) error(std::string("expected @") + name);
        advance();
    }

    Parameter parameter()
    {
        auto name = identifier();
        expect(TokenKind::COLON);
        return {std::move(name), typeName()};
    }

    void intrinsic(Model& model)
    {
        auto& function = model.intrinsics.emplace_back();
        for (;;) {
            if (!take(TokenKind::AT)) error("expected @Intrinsic");
            auto name = identifier();
            if (name == "Intrinsic") break;
            function.contracts.push_back(contract(std::move(name)));
        }
        if (function.contracts.empty()) error("expected a contract before @Intrinsic");
        expect(TokenKind::FUNC);
        function.name = identifier();
        expect(TokenKind::LT);
        if (identifier() != model.generic) error("expected model type parameter " + model.generic);
        expect(TokenKind::GT);
        expect(TokenKind::LPAREN);
        do {
            function.params.push_back(parameter());
        } while (take(TokenKind::COMMA));
        expect(TokenKind::RPAREN);
        expect(TokenKind::COLON);
        function.result = typeName();
    }

    std::string packageName()
    {
        advance();
        if (!take(TokenKind::PACKAGE)) return {};
        auto name = identifier();
        while (take(TokenKind::DOT)) {
            name += '.';
            name += identifier();
        }
        return name;
    }

    Model parse()
    {
        Model model;
        model.package = packageName();
        if (model.package.empty()) error("expected package declaration");
        annotation("Model");
        expect(TokenKind::CLASS);
        model.name = identifier();
        expect(TokenKind::LT);
        model.generic = identifier();
        expect(TokenKind::GT);
        expect(TokenKind::LCURL);
        while (token.kind != TokenKind::RCURL) {
            annotation("Ghost");
            expect(TokenKind::VAR);
            model.fields.push_back(parameter());
        }
        if (model.fields.empty()) error("expected at least one @Ghost field");
        advance();
        if (token.kind == TokenKind::END) error("expected at least one contracted @Intrinsic function");
        while (token.kind != TokenKind::END) intrinsic(model);
        return model;
    }
};

struct GhostType {
    Position at;
    std::string name, representation;
};

void blank(std::string& code, size_t begin, size_t end)
{
    for (auto i = begin; i < end;) {
        const auto nl = Utils::GetLineTerminatorLength(code.data() + i, code.data() + end);
        if (nl) i += nl;
        else code[i++] = ' ';
    }
}

// The SDK admits neither abstract type declarations nor aliases in class
// bodies. Keep a macro at the original location so the parser, not a token
// scan, decides which owner (if any) declares the associated type.
std::vector<GhostType> maskGhostTypes(const std::string& path, std::string& code, unsigned id,
    SourceManager& sources, DiagnosticEngine& diagnostics)
{
    std::vector<GhostType> types;
    if (code.find("Ghost") == std::string::npos) return types;
    const auto& source = sources.GetSource(id);
    Lexer lexer(id, source.buffer, diagnostics, sources);
    ModelParser p{path, sources, lexer};
    p.advance();
    while (p.token.kind != TokenKind::END) {
        const auto at = p.token.Begin();
        if (!p.take(TokenKind::AT)) {
            p.advance();
            continue;
        }
        if (p.token.kind != TokenKind::IDENTIFIER || p.token != "Ghost") continue;
        p.advance();
        const auto keyword = p.token.Begin();
        if (!p.take(TokenKind::TYPE)) continue;
        auto name = p.identifier();
        auto representation = p.take(TokenKind::ASSIGN) ? p.typeName() : std::string{};
        types.push_back({at, std::move(name), std::move(representation)});
        const auto start = source.PosToOffset(keyword);
        blank(code, start, source.PosToOffset(p.previousEnd));
        code.replace(start, 2, "()");
    }
    return types;
}

bool simpleType(const AST::Type& type, const std::string& name)
{
    using namespace AST;
    if (type.astKind != ASTKind::REF_TYPE) return false;
    const auto& ref = static_cast<const RefType&>(type);
    return !ref.ref.identifier.IsRaw() && ref.ref.identifier.Val() == name && ref.typeArguments.empty();
}

bool appliedTo(const AST::Type& type, std::string_view name, const std::string& generic)
{
    using namespace AST;
    if (type.astKind != ASTKind::REF_TYPE) return false;
    const auto& ref = static_cast<const RefType&>(type);
    return !ref.ref.identifier.IsRaw() && ref.ref.identifier.Val() == name && ref.typeArguments.size() == 1 &&
        simpleType(*ref.typeArguments.front(), generic);
}

const AST::FuncParam& positionalParameter(const AST::FuncBody& fn, const char* error)
{
    if (fn.generic || fn.paramLists.size() != 1 || fn.paramLists.front()->hasVariableLenArg ||
        fn.paramLists.front()->params.size() != 1) reject(fn, error);
    const auto& param = *fn.paramLists.front()->params.front();
    if (param.identifier.IsRaw() || param.identifier.Val() == "_" || !param.annotations.empty() ||
        !param.modifiers.empty() || param.isNamedParam || param.assignment || param.hasLetOrVar || !param.type) {
        reject(param, error);
    }
    return param;
}

const AST::FuncBody& specFunction(const AST::Decl& owner, const AST::Decl& decl, const GhostType* type, bool pure)
{
    using namespace AST;
    const auto* error = pure ? "invalid @Pure observation: expected static func name(q: Q): Seq<T>" :
        "invalid @Predicate declaration: expected an instance function with one positional model parameter";
    if (decl.astKind != ASTKind::FUNC_DECL || decl.TestAttr(Attribute::CONSTRUCTOR) ||
        !decl.annotations.empty() || decl.identifier.IsRaw() || decl.modifiers.size() != (pure ? 1 : 0) ||
        (pure && decl.modifiers.begin()->modifier != TokenKind::STATIC)) reject(decl, error);
    const auto& fn = *static_cast<const FuncDecl&>(decl).funcBody;
    const auto& generic = owner.generic->typeParameters.front()->identifier.Val();
    const bool abstract = owner.astKind == ASTKind::INTERFACE_DECL;
    const auto& param = positionalParameter(fn, error);
    if ((pure ? !fn.retType || !appliedTo(*fn.retType, "Seq", generic) : !!fn.retType) ||
        (abstract ? !!fn.body : !fn.body || fn.body->body.size() != 1 || !fn.body->body.front()->IsExpr())) {
        reject(decl, error);
    }
    if (type ? !simpleType(*param.type, type->name) : !appliedTo(*param.type, "Seq", generic)) {
        reject(param, error);
    }
    return fn;
}

Macro expression(const char* name, const AST::FuncBody& fn, SourceManager& sources)
{
    const auto start = fn.body->leftCurlPos + 1;
    return {name, sources.GetContentBetween(start, fn.body->rightCurlPos), start.line, start.column};
}

Predicate readPredicate(const Model& model, const AST::Decl& owner, const AST::Decl& decl,
    const AST::FuncBody& fn, SourceManager& sources)
{
    using namespace AST;
    const auto& generic = owner.generic->typeParameters.front()->identifier.Val();
    const auto& param = *fn.paramLists.front()->params.front();

    // Only the first selection in this.a.b belongs to this owner. Resolve it
    // against actual declarations, in declaration order, not against text.
    std::unordered_map<std::string_view, bool> referenced;
    ConstWalker(&*fn.body, [&](Ptr<const Node> node) {
        if (node->astKind == ASTKind::MEMBER_ACCESS) {
            const auto& access = static_cast<const MemberAccess&>(*node);
            const Expr* base = &*access.baseExpr;
            while (base->astKind == ASTKind::PAREN_EXPR) base = &*static_cast<const ParenExpr&>(*base).expr;
            if (base->astKind == ASTKind::REF_EXPR && static_cast<const RefExpr&>(*base).isThis) {
                referenced.emplace(access.field.Val(), false);
            }
        }
        return VisitAction::WALK_CHILDREN;
    }).Walk();

    Predicate predicate;
    predicate.owner = owner.identifier.Val();
    predicate.name = decl.identifier.Val();
    const bool outer = owner.astKind == ASTKind::CLASS_DECL;
    predicate.param = {param.identifier.Val(), outer ? model.name + "<" + model.generic + ">." + model.associated.name :
        "Seq<" + model.generic + ">"};
    const auto* container = outer ? "Array" : "RawArray";
    for (const auto& member : owner.GetMemberDecls()) {
        if (member->astKind != ASTKind::VAR_DECL) continue;
        const auto& field = static_cast<const VarDecl&>(*member);
        auto it = referenced.find(field.identifier.Val());
        if (it == referenced.end()) continue;
        if (it->second || field.identifier.IsRaw() || field.TestAttr(Attribute::STATIC) || field.isConst ||
            field.isVar != outer || !field.type) {
            reject(field, "invalid @Predicate field: expected a unique explicitly typed instance field");
        }
        it->second = true;
        if (field.type->astKind == ASTKind::PRIMITIVE_TYPE &&
            static_cast<const PrimitiveType&>(*field.type).kind == TypeKind::TYPE_INT64) {
            predicate.fields.push_back({field.identifier.Val(), "Int64"});
        } else if (appliedTo(*field.type, container, generic)) {
            predicate.fields.push_back({field.identifier.Val(), container + ("<" + model.generic + ">")});
        } else {
            reject(field, "invalid @Predicate field type");
        }
    }
    if (predicate.fields.size() != referenced.size()) reject(decl, "invalid @Predicate field: no instance declaration");
    predicate.body = expression("Predicate", fn, sources);
    return predicate;
}

Macro memberContract(const AST::MacroInvocation& call, SourceManager& sources)
{
    const auto start = call.leftSquarePos + 1;
    return {call.macroCallDiagInfo.fullName, sources.GetContentBetween(start, call.rightSquarePos),
        start.line, start.column};
}

void readBound(Model& model, const AST::Decl& owner, SourceManager& sources)
{
    using namespace AST;
    if (!owner.annotations.empty()) reject(owner, "invalid bound interface declaration");
    model.bound.name = nameOf(owner);
    model.bound.generic = owner.generic->typeParameters.front()->identifier.Val();
    const auto& generic = model.bound.generic;
    std::unordered_map<std::string_view, bool> names;
    for (const auto& member : owner.GetMemberDecls()) {
        const Decl* decl = &*member;
        std::vector<Macro> contracts;
        bool pure = false;
        while (decl->astKind == ASTKind::MACRO_EXPAND_DECL) {
            const auto& call = static_cast<const MacroExpandDecl&>(*decl).invocation;
            const auto& name = call.macroCallDiagInfo.fullName;
            if (pure || call.isCompileTimeVisible || call.hasParenthesis || !call.decl ||
                !decl->annotations.empty() || !decl->modifiers.empty()) {
                reject(*decl, "invalid bound member contract");
            }
            if (name == "Pure" && !call.hasAttr && contracts.empty()) {
                pure = true;
            } else if ((name == "Requires" || name == "Ensures") && call.hasAttr) {
                contracts.push_back(memberContract(call, sources));
            } else {
                reject(*decl, "invalid bound member contract");
            }
            decl = &*call.decl;
        }
        ConstWalker(decl, [](Ptr<const Node> node) {
            if (node->IsMacroCallNode()) reject(*node, "invalid bound member contract");
            return VisitAction::WALK_CHILDREN;
        }).Walk();

        // Unannotated overloads (e.g. unary minus) do not supply a contract.
        // A second declaration for the contracted operand type is ambiguous.
        const bool annotated = pure || !contracts.empty();
        if (!annotated && decl->astKind == ASTKind::FUNC_DECL && decl->TestAttr(Attribute::OPERATOR)) {
            const auto& fn = *static_cast<const FuncDecl&>(*decl).funcBody;
            if (fn.generic || fn.paramLists.size() != 1 || fn.paramLists.front()->params.size() != 1) continue;
            const auto& param = *fn.paramLists.front()->params.front();
            if (!param.type || !simpleType(*param.type, generic)) continue;
        }
        auto [it, inserted] = names.emplace(decl->identifier.Val(), annotated);
        if (!inserted && (annotated || it->second)) reject(*decl, "ambiguous bound member");
        if (!annotated) continue;

        const auto* error = pure ? "invalid bound @Pure observation" : "invalid bound member declaration";
        if (decl->astKind != ASTKind::FUNC_DECL || decl->TestAttr(Attribute::CONSTRUCTOR) ||
            decl->identifier.IsRaw() || !decl->annotations.empty()) reject(*decl, error);
        const auto& func = static_cast<const FuncDecl&>(*decl);
        const auto& fn = *func.funcBody;
        const auto& param = positionalParameter(fn, error);
        if (func.isConst || !simpleType(*param.type, generic) || !fn.retType) reject(func, error);
        const bool boolean = fn.retType->astKind == ASTKind::PRIMITIVE_TYPE &&
            static_cast<const PrimitiveType&>(*fn.retType).kind == TypeKind::TYPE_BOOLEAN;
        std::string result;
        if (boolean) result = "Bool";
        else if (simpleType(*fn.retType, generic)) result = model.generic;
        else if (simpleType(*fn.retType, "Ordering")) result = "Ordering";
        else reject(func, error);
        if (pure) {
            if (!func.modifiers.empty() || fn.body) reject(func, error);
            model.bound.observations.push_back({nameOf(func), std::move(result)});
        } else {
            const bool op = func.TestAttr(Attribute::OPERATOR);
            if (func.modifiers.size() != (op ? 1u : 0u) || param.identifier.Val() == "result") reject(func, error);
            auto& spec = model.intrinsics.emplace_back();
            spec.member = op ? "operator" : "method";
            spec.name = op ? operation(func, func.op) : nameOf(func);
            spec.params = {{"this", model.generic}, {nameOf(param), model.generic}};
            spec.result = std::move(result);
            spec.contracts = std::move(contracts);
        }
    }
}

// Read the declaration wrappers themselves. Neither documentation nor
// executable calls with the same spelling can supply a contract.
void readMembers(Model& model, const AST::Decl& owner, const std::vector<GhostType>& types, SourceManager& sources,
    bool isBound)
{
    using namespace AST;
    const bool outer = owner.astKind == ASTKind::CLASS_DECL;
    const bool interface = owner.astKind == ASTKind::INTERFACE_DECL;
    if (!owner.TestAttr(Attribute::PUBLIC) || (!interface && owner.IsOpen()) || owner.identifier.IsRaw() ||
        !owner.generic || owner.generic->typeParameters.size() != 1 || !owner.generic->genericConstraints.empty() ||
        owner.generic->typeParameters.front()->identifier.IsRaw()) {
        reject(owner, outer ? "expected a closed public class with one unconstrained type parameter" :
            interface ? "expected a public interface with one unconstrained type parameter" :
            "expected std.core.Array with one unconstrained type parameter");
    }
    if (isBound) return readBound(model, owner, sources);
    const auto& generic = owner.generic->typeParameters.front()->identifier.Val();
    auto& associated = model.associated;
    if (outer) {
        model.generic = generic;
        const auto& bases = static_cast<const ClassDecl&>(owner).inheritedTypes;
        if (bases.size() != 1 || bases.front()->astKind != ASTKind::REF_TYPE) {
            reject(owner, "expected a single inherited interface applied to the class type parameter");
        }
        const auto& base = static_cast<const RefType&>(*bases.front());
        associated.interfaceName = base.ref.identifier.Val();
        if (!appliedTo(base, associated.interfaceName, generic)) {
            reject(owner, "expected a single inherited interface applied to the class type parameter");
        }
    }
    const GhostType* type = nullptr;
    const Decl* predicate = nullptr;
    const Decl* observation = nullptr;
    for (const auto& member : owner.GetMemberDecls()) {
        const Decl* decl = &*member;
        std::vector<Macro> contracts;
        while (decl->astKind == ASTKind::MACRO_EXPAND_DECL) {
            const auto& call = static_cast<const MacroExpandDecl&>(*decl).invocation;
            const auto& name = call.macroCallDiagInfo.fullName;
            if ((outer || interface) && name == "Ghost") {
                const auto it = std::find_if(types.begin(), types.end(),
                    [&](const GhostType& mask) { return mask.at == call.atPos; });
                if (type || it == types.end() || call.isCompileTimeVisible || !call.hasParenthesis || call.hasAttr ||
                    !contracts.empty() || !decl->annotations.empty() || !decl->modifiers.empty()) {
                    reject(*decl, "expected exactly one @Ghost type per owner");
                }
                type = &*it;
                break;
            }
            if (name == "Predicate" || ((outer || interface) && name == "Pure")) {
                const bool pure = name == "Pure";
                auto& target = pure ? observation : predicate;
                if (target || (call.decl && call.decl->astKind == ASTKind::MACRO_EXPAND_DECL &&
                    static_cast<const MacroExpandDecl&>(*call.decl).invocation.macroCallDiagInfo.fullName == name)) {
                    reject(*decl, pure ? "expected exactly one @Pure observation per owner" :
                        "expected exactly one @Predicate per owner");
                }
                if (call.isCompileTimeVisible || call.hasParenthesis || call.hasAttr || !call.decl ||
                    !contracts.empty() || !decl->annotations.empty() || !decl->modifiers.empty()) {
                    reject(*decl, pure ? "invalid @Pure observation" : "invalid @Predicate declaration");
                }
                target = &*call.decl;
                break;
            }
            if (!outer || call.isCompileTimeVisible || call.hasParenthesis || !call.decl || !call.hasAttr ||
                (name != "Given" && name != "Requires" && name != "Ensures")) {
                reject(*decl, "expected @Predicate or a member contract");
            }
            contracts.push_back(memberContract(call, sources));
            decl = &*call.decl;
        }
        if (contracts.empty()) continue;
        if (!decl->TestAttr(Attribute::PUBLIC) || decl->TestAttr(Attribute::STATIC)) {
            reject(*decl, "expected a public instance member");
        }
        auto& spec = model.intrinsics.emplace_back();
        spec.name = decl->identifier.Val();
        spec.contracts = std::move(contracts);
        spec.params.push_back({"this", model.name + "<" + model.generic + ">"});
        if (decl->astKind == ASTKind::PROP_DECL) {
            const auto& prop = static_cast<const PropDecl&>(*decl);
            if (!prop.type || prop.getters.size() != 1 || !prop.setters.empty()) reject(prop, "expected a getter");
            spec.member = "property";
            spec.result = prop.type->ToString();
        } else {
            if (decl->astKind != ASTKind::FUNC_DECL || spec.name != "[]" || !decl->TestAttr(Attribute::OPERATOR)) {
                reject(*decl, "expected a property or index operator");
            }
            const auto& body = *static_cast<const FuncDecl&>(*decl).funcBody;
            if (body.generic || !body.retType || body.paramLists.size() != 1) reject(*decl, "invalid index operator");
            const auto& params = body.paramLists.front()->params;
            if (params.size() != 1 && params.size() != 2) reject(*decl, "expected a single index");
            for (size_t i = 0; i < params.size(); ++i) {
                const auto& p = *params[i];
                if (!p.type || p.assignment || p.isNamedParam != (i == 1) || (i == 1 && p.identifier.Val() != "value")) {
                    reject(p, "expected positional index and named setter value");
                }
                spec.params.push_back({p.identifier.Val(), p.type->ToString()});
            }
            spec.member = params.size() == 1 ? "indexGet" : "indexSet";
            spec.result = body.retType->ToString();
        }
    }
    if (!predicate) reject(owner, "expected exactly one @Predicate per owner");
    if (outer || interface) {
        if (!type) reject(owner, "expected exactly one @Ghost type per owner");
        if (!observation) reject(owner, "expected exactly one @Pure observation per owner");
        if (type->name == generic || type->name == "Seq" || type->name == owner.identifier.Val()) {
            reject(owner, "ambiguous associated type name");
        }
        if (interface ? !type->representation.empty() : type->representation != "Seq<" + generic + ">") {
            reject(owner, interface ? "expected abstract @Ghost type" : "expected associated type representation Seq<T>");
        }
        const auto& fn = specFunction(owner, *observation, type, true);
        if (predicate->identifier.Val() == observation->identifier.Val()) reject(owner, "ambiguous model member");
        if (interface) {
            if (type->name != associated.name || observation->identifier.Val() != associated.observation ||
                predicate->identifier.Val() != model.predicates.front().name) {
                reject(owner, "associated declarations do not match the inherited interface");
            }
        } else {
            associated.name = type->name;
            associated.representation = type->representation;
            associated.observation = observation->identifier.Val();
            associated.parameter = fn.paramLists.front()->params.front()->identifier.Val();
            associated.body = expression("Observation", fn, sources);
        }
    }
    const auto& fn = specFunction(owner, *predicate, type, false);
    if (interface) return;
    if (outer && model.intrinsics.empty()) reject(owner, "missing member contracts");
    model.predicates.push_back(readPredicate(model, owner, *predicate, fn, sources));
}
} // namespace

// The compiler needs the package before parsing, to select the prelude and
// collect same-package declarations. Capture checks the actual AST again.
std::string sourcePackage(const std::string& path, const std::string& code)
{
    SourceManager sources;
    DiagnosticEngine diagnostics;
    diagnostics.SetSourceManager(&sources);
    Lexer lexer(code, diagnostics, sources);
    return ModelParser{path, sources, lexer}.packageName();
}

Model parseModel(const std::string& path)
{
    std::string reason;
    auto code = FileUtil::ReadFileContent(path, reason);
    if (!code) throw std::runtime_error(reason);
    SourceManager sources;
    DiagnosticEngine diagnostics;
    diagnostics.SetSourceManager(&sources);
    const auto id = sources.AddSource(path, *code);
    Lexer lexer(id, sources.GetSource(id).buffer, diagnostics, sources);
    auto model = ModelParser{path, sources, lexer}.parse();
    if (diagnostics.GetErrorCount()) throw std::runtime_error(path + ": invalid external model");
    return model;
}

namespace {
void readOwner(Model& model, const std::string& package, const std::string& name, AST::ASTKind kind,
    const std::vector<std::string>& roots, bool isBound = false)
{
    bool found = false;
    auto relative = package;
    std::replace(relative.begin(), relative.end(), '.', '/');
    for (const auto& root : roots) {
        const auto dir = std::filesystem::path(root) / relative;
        if (!std::filesystem::is_directory(dir)) continue;
        for (const auto& entry : std::filesystem::directory_iterator(dir)) {
            const auto& path = entry.path();
            if (path.extension() != ".cj" || path.stem().extension() == ".model" || !entry.is_regular_file()) continue;
            std::string reason;
            auto code = FileUtil::ReadFileContent(path.string(), reason);
            if (!code) throw std::runtime_error(reason);
            if (code->find(name) == std::string::npos ||
                (kind == AST::ASTKind::INTERFACE_DECL && code->find("interface") == std::string::npos)) continue;
            SourceManager sources;
            DiagnosticEngine diagnostics;
            diagnostics.SetSourceManager(&sources);
            auto id = sources.AddSource(path.string(), *code);
            const auto types = maskGhostTypes(path.string(), *code, id, sources, diagnostics);
            Parser parser(id, *code, diagnostics, sources);
            auto file = parser.ParseTopLevel();
            if (diagnostics.GetErrorCount() || !file || !file->package || file->package->GetPackageName() != package) {
                throw std::runtime_error("invalid contract source for " + package + ": " + path.string());
            }
            for (const auto& decl : file->decls) {
                if (decl->astKind != kind || decl->identifier.Val() != name) continue;
                if (found) reject(*decl, "ambiguous contracted owner");
                readMembers(model, *decl, types, sources, isBound);
                found = true;
                std::cerr << "Assuming " << package << "." << name
                          << (isBound ? " bound contracts" :
                              kind == AST::ASTKind::CLASS_DECL ? " member contracts" :
                              kind == AST::ASTKind::INTERFACE_DECL ? " associated declarations" : " @Predicate")
                          << " from " << path.string() << '\n';
            }
        }
        if (found) {
            // A flat .cjo can lose to the SDK's module-qualified copy.
            const auto module = package.substr(0, package.find('.'));
            for (const auto& search : roots) {
                if (std::filesystem::is_regular_file(std::filesystem::path(search) / module / (package + ".cjo"))) {
                    return;
                }
            }
            throw std::runtime_error("compiled module for " + package + " not found on --import-path");
        }
        break; // Never mix versions by falling through to a later package root.
    }
    throw std::runtime_error("annotated source for " + package + "." + name + " not found on --import-path");
}
} // namespace

Model importContracts(const std::string& package, const std::string& name, const std::vector<std::string>& roots,
    const std::string& bound)
{
    Model model;
    model.imported = true;
    model.package = package;
    model.name = name;
    readOwner(model, package, name, AST::ASTKind::CLASS_DECL, roots);
    readOwner(model, package, model.associated.interfaceName, AST::ASTKind::INTERFACE_DECL, roots);
    readOwner(model, "std.core", "Array", AST::ASTKind::STRUCT_DECL, roots);
    if (!bound.empty()) readOwner(model, "std.core", bound, AST::ASTKind::INTERFACE_DECL, roots, true);

    const auto path = FileUtil::FindSerializationFile("std.core", ".model.cj", roots);
    if (path.empty()) throw std::runtime_error("model for std.core not found on --import-path");
    auto raw = parseModel(path);
    if (raw.package != "std.core") throw std::runtime_error(path + ": expected package std.core, got " + raw.package);
    if (raw.name != "RawArray" || raw.fields.size() != 1 || raw.fields.front().name != "contents" ||
        raw.fields.front().type != "Seq<" + raw.generic + ">") {
        throw std::runtime_error(path + ": expected RawArray.contents: Seq<T>");
    }
    std::cerr << "Using RawArray.contents from " << path << '\n';
    model.fields = std::move(raw.fields);
    // Rebind the model's parameter before specializing the entire chain at the client.
    model.fields.front().type = "Seq<" + model.generic + ">";
    return model;
}

// Library and experiment sources only, never the checked client.
// Use the same SDK token masks and declaration boundaries as readOwner.
std::string eraseAnnotations(const std::string& path, std::string code)
{
    using namespace AST;
    SourceManager sources;
    DiagnosticEngine diagnostics;
    diagnostics.SetSourceManager(&sources);
    const auto id = sources.AddSource(path, code);
    const auto& source = sources.GetSource(id);
    const auto types = maskGhostTypes(path, code, id, sources, diagnostics);
    Parser parser(id, code, diagnostics, sources);
    auto file = parser.ParseTopLevel();
    if (!file || diagnostics.GetErrorCount()) throw std::runtime_error("cannot parse annotated source");
    size_t erasedTypes = 0;
    Walker(file.get(), [&](Ptr<Node> node) {
        auto call = node->GetInvocation();
        if (!call) return VisitAction::WALK_CHILDREN;
        const auto& name = call->macroCallDiagInfo.fullName;
        const bool prefix = name == "Requires" || name == "Ensures" || name == "Given" ||
            name == "Invariant" || name == "Decreases";
        const bool step = name == "Assert" || name == "Invariant" || name == "Decreases" ||
            name == "Proof" || name == "Witness";
        const bool observation = name == "Pure" && call->decl && call->decl->astKind == ASTKind::FUNC_DECL &&
            (call->decl->TestAttr(Attribute::STATIC) || !static_cast<const FuncDecl&>(*call->decl).funcBody->body);
        const bool ghost = name == "Ghost" || name == "Predicate" || name == "Protocol" || observation;
        Position end;
        if (prefix && call->hasAttr && call->decl) {
            end = call->rightSquarePos + 1;
        } else if (name == "Ghost" && call->hasParenthesis && erasedTypes < types.size() &&
            call->atPos == types[erasedTypes].at) {
            ++erasedTypes;
            end = node->end;
        } else if ((ghost && call->decl) || (step && call->hasParenthesis && !call->hasAttr)) {
            end = node->end;
        } else {
            // Leave unrelated SDK macros to the native compiler.
            return VisitAction::WALK_CHILDREN;
        }
        blank(code, source.PosToOffset(call->atPos), source.PosToOffset(end));
        return ghost ? VisitAction::SKIP_CHILDREN : VisitAction::WALK_CHILDREN;
    }).Walk();
    if (erasedTypes != types.size()) throw std::runtime_error("unmatched @Ghost type");
    return code;
}
} // namespace fcj
