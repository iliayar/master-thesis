#include "formal_cangjie.h"

#include "cangjie/AST/Walker.h"
#include "cangjie/Frontend/CompilerInstance.h"
#include "cangjie/Parse/Parser.h"

namespace fcj {
using namespace Cangjie;
using namespace Cangjie::AST;

namespace {
// Work on the parser's actual wrappers, before macro loading or conditional
// compilation. Only the executable argument of CallProof is parsed again.
struct Capture {
    CompilerInstance& compiler;
    File& file;
    Macros& macros;

    const std::string& name(const MacroInvocation& call) const
    {
        return call.macroCallDiagInfo.fullName;
    }

    Macro capture(const Node& node, const MacroInvocation& call)
    {
        if (call.isCompileTimeVisible) reject(node, "compile-time visible verification macro");
        auto begin = call.hasAttr ? call.leftSquarePos : call.leftParenPos;
        auto end = call.hasAttr ? call.rightSquarePos : call.rightParenPos;
        const auto start = begin + 1;
        return {name(call), compiler.GetSourceManager().GetContentBetween(start, end), start.line, start.column};
    }

    void contracts(OwnedPtr<Decl>& decl)
    {
        std::vector<Macro> attributes;
        while (decl->astKind == ASTKind::MACRO_EXPAND_DECL) {
            auto& call = static_cast<MacroExpandDecl&>(*decl).invocation;
            const auto& id = name(call);
            if (!decl->annotations.empty() || !call.decl || call.hasParenthesis ||
                (id != "Requires" && id != "Ensures" && id != "Given" && id != "Decreases") ||
                !call.hasAttr) {
                reject(*decl, "expected a verification contract on a function");
            }
            attributes.push_back(capture(*decl, call));
            auto inner = std::move(call.decl);
            decl = std::move(inner);
        }
        if (attributes.empty()) return;
        if (decl->astKind != ASTKind::FUNC_DECL) reject(*decl, "contract on a non-function");
        macros.emplace(&*decl, std::move(attributes));
    }

    template<class T> void callProof(OwnedPtr<T>& expr)
    {
        if (!expr || expr->astKind != ASTKind::MACRO_EXPAND_EXPR) return;
        auto& call = *expr->GetInvocation();
        if (name(call) != "CallProof" || !call.hasAttr || !call.hasParenthesis) {
            reject(*expr, "expected @CallProof[evidence](call) in expression position");
        }
        Parser parser(call.args, compiler.diag, compiler.GetSourceManager());
        parser.SetCompileOptions(compiler.invocation.globalOptions);
        parser.SetCurFile(&file);
        auto executable = parser.ParseExpr();
        if (compiler.diag.GetErrorCount() || !executable || executable->astKind != ASTKind::CALL_EXPR ||
            !parser.Skip(TokenKind::END)) {
            reject(*expr, "@CallProof must wrap exactly one call");
        }
        macros[&*executable].push_back(capture(*expr, call));
        expr = std::move(executable);
    }

    void loopHead(WhileExpr& loop)
    {
        auto& nodes = loop.body->body;
        size_t count = 0;
        while (count < nodes.size() && nodes[count]->astKind == ASTKind::MACRO_EXPAND_EXPR) {
            auto& call = *nodes[count]->GetInvocation();
            if (name(call) != "Invariant" && name(call) != "Decreases") break;
            if (call.hasAttr || !call.hasParenthesis) reject(*nodes[count], "expected a loop annotation with (...)");
            macros[&loop].push_back(capture(*nodes[count], call));
            ++count;
        }
        nodes.erase(nodes.begin(), nodes.begin() + count);
    }

    void statements(Block& block)
    {
        // Keep proof steps separate from annotations on the executable node.
        // Entries still pending after the last node belong to this block's end.
        auto& nodes = block.body;
        std::vector<Macro> proofs;
        size_t pending = 0;
        size_t kept = 0;
        for (size_t i = 0; i < nodes.size(); ++i) {
            auto& node = nodes[i];
            if (node->astKind == ASTKind::MACRO_EXPAND_EXPR) {
                auto& call = *node->GetInvocation();
                if ((name(call) == "Assert" || name(call) == "Proof" || name(call) == "Witness") &&
                    !call.hasAttr && call.hasParenthesis) {
                    // Check before lowering folds `return if ...` into a tail branch.
                    if (kept && nodes[kept - 1]->astKind == ASTKind::RETURN_EXPR) {
                        reject(*node, "proof step after explicit return");
                    }
                    proofs.push_back(capture(*node, call));
                    continue;
                }
                callProof(node);
            }
            // Anchor to the surviving call, never to its discarded wrapper.
            while (pending < proofs.size()) proofs[pending++].before = &*node;
            if (kept != i) nodes[kept] = std::move(node);
            ++kept;
        }
        nodes.resize(kept);
        if (!proofs.empty()) macros.emplace(&block, std::move(proofs));
    }

    void run()
    {
        if (file.feature || file.package || file.imports.size() > 1) reject(file, "features, packages or imports");
        for (const auto& import : file.imports) {
            if (import->modifier || !import->annotations.empty() || !import->IsImportAll() ||
                import->content.hasDoubleColon || import->content.GetPrefixPath() != "formal") {
                reject(*import, "only import formal.* is supported");
            }
        }
        file.imports.clear();
        for (auto& decl : file.decls) contracts(decl);
        Walker(&file, [&](Ptr<Node> node) {
            if (node->astKind == ASTKind::ANNOTATION || node->IsMacroCallNode()) {
                reject(*node, "unknown or misplaced annotation or macro");
            }
            // Replace wrappers through their owning pointers before walking children.
            switch (node->astKind) {
                case ASTKind::BLOCK: statements(static_cast<Block&>(*node)); break;
                case ASTKind::WHILE_EXPR: {
                    auto& loop = static_cast<WhileExpr&>(*node);
                    loopHead(loop);
                    callProof(loop.condExpr);
                    break;
                }
                case ASTKind::IF_EXPR: callProof(static_cast<IfExpr&>(*node).condExpr); break;
                case ASTKind::VAR_DECL: callProof(static_cast<VarDecl&>(*node).initializer); break;
                case ASTKind::ASSIGN_EXPR: callProof(static_cast<AssignExpr&>(*node).rightExpr); break;
                case ASTKind::RETURN_EXPR: callProof(static_cast<ReturnExpr&>(*node).expr); break;
                case ASTKind::PAREN_EXPR: callProof(static_cast<ParenExpr&>(*node).expr); break;
                case ASTKind::FUNC_ARG: callProof(static_cast<FuncArg&>(*node).expr); break;
                case ASTKind::BINARY_EXPR: {
                    auto& binary = static_cast<BinaryExpr&>(*node);
                    callProof(binary.leftExpr);
                    callProof(binary.rightExpr);
                    break;
                }
                default: break;
            }
            return VisitAction::WALK_CHILDREN;
        }).Walk();
        file.hasMacro = false;
    }
};
} // namespace

void captureMacros(CompilerInstance& compiler, File& file, Macros& macros)
{
    Capture{compiler, file, macros}.run();
}
} // namespace fcj
