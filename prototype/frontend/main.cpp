#include "formal_cangjie.h"

#include "cangjie/AST/Walker.h"
#include "cangjie/Frontend/CompilerInstance.h"
#include "cangjie/Utils/Utils.h"

#include <filesystem>
#include <iostream>
#include <stdexcept>
#include <unordered_map>

namespace {
using namespace Cangjie;
using namespace Cangjie::AST;

[[noreturn]] void reject(const Node& node, const char* message)
{
    throw std::runtime_error(std::to_string(node.begin.line) + ":" + std::to_string(node.begin.column) +
        ": unsupported: " + message);
}

class Frontend final : public CompilerInstance {
public:
    using CompilerInstance::CompilerInstance;

    File& source()
    {
        auto packages = GetSourcePackages();
        if (packages.size() != 1 || packages.front()->files.size() != 1) {
            throw std::runtime_error("expected one source file");
        }
        return *packages.front()->files.front();
    }

    bool PerformParse() override
    {
        if (!CompilerInstance::PerformParse()) return false;
        auto& file = source();
        if (file.feature || file.package || !file.imports.empty() || file.hasMacro) {
            reject(file, "features, packages, imports or macros");
        }
        // TODO: retain verification annotations and their targets before expansion.
        // In particular, do not let conditional compilation silently remove declarations.
        Walker(&file, [](Ptr<Node> node) {
            if (node->astKind == ASTKind::ANNOTATION || node->IsMacroCallNode()) {
                reject(*node, "annotation or macro");
            }
            return VisitAction::WALK_CHILDREN;
        }).Walk();
        return true;
    }
};

void requireInt64(const Node& node)
{
    if (!node.GetTy() || node.TyKind() != TypeKind::TYPE_INT64) reject(node, "expected Int64");
}

class Lowering {
    // Bind by resolved declaration, not source spelling.
    std::unordered_map<const Decl*, fcj::Value> bindings;
    std::vector<fcj::Step> steps;
    size_t arity = 0;

    fcj::Value value(const Node& node)
    {
        requireInt64(node);
        switch (node.astKind) {
            case ASTKind::REF_EXPR: {
                auto it = bindings.find(node.GetTarget().get());
                if (it == bindings.end()) reject(node, "nonlocal reference");
                return it->second;
            }
            case ASTKind::LIT_CONST_EXPR: {
                const auto& literal = static_cast<const LitConstExpr&>(node);
                if (literal.kind != LitConstKind::INTEGER || literal.constNumValue.asInt.IsOutOfRange()) {
                    reject(node, "expected an in-range integer literal");
                }
                return literal.constNumValue.asInt.Int64();
            }
            case ASTKind::PAREN_EXPR:
                return value(*static_cast<const ParenExpr&>(node).expr);
            case ASTKind::BINARY_EXPR: {
                const auto& expr = static_cast<const BinaryExpr&>(node);
                // TODO: carry the resolved overflow policy when adding wrapping arithmetic.
                fcj::Op op;
                switch (expr.op) {
                    case TokenKind::ADD: op = fcj::Op::Add; break;
                    case TokenKind::SUB: op = fcj::Op::Sub; break;
                    default: reject(node, "expected + or -");
                }
                auto left = value(*expr.leftExpr);
                auto right = value(*expr.rightExpr);
                steps.push_back({op, left, right});
                return fcj::Slot{arity + steps.size() - 1};
            }
            // TODO: lower calls to explicit steps with resolved callee IDs and source spans.
            default: reject(node, "expected an integer, local reference or arithmetic expression");
        }
    }

    void bind(const Node& node)
    {
        if (node.astKind != ASTKind::VAR_DECL) reject(node, "expected a simple let binding");
        const auto& local = static_cast<const VarDecl&>(node);
        if (local.isVar || local.isConst || !local.initializer) reject(node, "expected let with initializer");
        requireInt64(local);
        bindings.emplace(&local, value(*local.initializer));
    }

public:
    fcj::Function function(const Decl& decl)
    {
        if (decl.astKind != ASTKind::FUNC_DECL) reject(decl, "expected a top-level function");
        const auto& fn = static_cast<const FuncDecl&>(decl);
        const auto& name = fn.identifier.Val();
        if (fn.identifier.IsRaw() || name.empty() ||
            name.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_") != std::string::npos) {
            reject(fn, "expected an ordinary ASCII function name");
        }
        if (!fn.modifiers.empty() || fn.generic || fn.isConst || !fn.funcBody) reject(fn, "function modifiers or generics");
        const auto& body = *fn.funcBody;
        if (body.generic || body.paramLists.size() != 1 || body.paramLists[0]->hasVariableLenArg ||
            !body.retType || !body.body || body.body->body.empty()) {
            reject(fn, "expected parameters, explicit Int64 return type and function body");
        }
        requireInt64(*body.retType);
        for (const auto& param : body.paramLists[0]->params) {
            if (param->isNamedParam || param->assignment || param->hasLetOrVar) reject(*param, "non-positional parameter");
            requireInt64(*param);
            bindings.emplace(&*param, fcj::Slot{arity++});
        }
        const auto& nodes = body.body->body;
        for (size_t i = 0; i + 1 < nodes.size(); ++i) bind(*nodes[i]);
        const Node* last = &*nodes.back();
        if (last->astKind == ASTKind::RETURN_EXPR) last = &*static_cast<const ReturnExpr&>(*last).expr;
        auto result = value(*last);
        return {name, arity, std::move(steps), result};
    }
};

void translate(const std::string& path, const char** envp)
{
    SourceManager sources;
    DiagnosticEngine diagnostics;
    diagnostics.SetSourceManager(&sources);
    CompilerInvocation invocation;
    auto& options = invocation.frontendOptions;
    options.ReadPathsFromEnvironmentVars(Utils::StringifyEnvironmentPointer(envp));
    if (!options.environment.cangjieHome) throw std::runtime_error("set CANGJIE_HOME to the compiler SDK");
    options.cangjieHome = *options.environment.cangjieHome;
    options.executablePath = options.cangjieHome + "/bin/cjc-frontend";
    if (!invocation.ParseArgs({options.executablePath, "--output-type=staticlib", std::filesystem::absolute(path).string()})) {
        throw std::runtime_error("invalid compiler arguments");
    }
    Frontend compiler(invocation, diagnostics);
    if (!compiler.Compile(CompileStage::SEMA) || diagnostics.GetErrorCount() != 0) {
        throw std::runtime_error("Cangjie compilation failed");
    }
    const auto& decls = compiler.source().decls;
    if (decls.empty()) throw std::runtime_error("expected at least one function");
    // Publish nothing if any later declaration is unsupported.
    fcj::Program program;
    program.reserve(decls.size());
    for (const auto& decl : decls) program.push_back(Lowering().function(*decl));
    fcj::writeJson(std::cout, program);
}
} // namespace

int main(int argc, const char** argv, const char** envp)
{
    if (argc != 2) {
        std::cerr << "usage: cj2fcj source.cj\n";
        return 2;
    }
    try {
        translate(argv[1], envp);
    } catch (const std::exception& error) {
        std::cerr << argv[1] << ':' << error.what() << '\n';
        return 1;
    }
    return 0;
}
