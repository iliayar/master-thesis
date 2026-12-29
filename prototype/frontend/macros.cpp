#include "formal_cangjie.h"

#include "cangjie/AST/Walker.h"
#include "cangjie/Frontend/CompilerInstance.h"
#include "cangjie/Lex/Lexer.h"
#include "cangjie/Parse/Parser.h"

#include <algorithm>
#include <stdexcept>

namespace fcj {
using namespace Cangjie;
using namespace Cangjie::AST;

namespace {
const char* visibilityName(TokenKind kind)
{
    switch (kind) {
        case TokenKind::PUBLIC: return "public";
        case TokenKind::PROTECTED: return "protected";
        case TokenKind::INTERNAL: return "internal";
        case TokenKind::PRIVATE: return "private";
        default: return nullptr;
    }
}

struct MaskedPure {
    Position func;
    Position leftBrace;
    Position end;
    std::string payload;
};

// Bare @Pure takes a declaration, so the Cangjie parser would try to parse
// its specification expression as executable code. Blank only the interior
// of candidate top-level bodies, preserving every subsequent byte position.
// Capture must match every such span to a real @Pure FuncDecl before Sema.
std::vector<MaskedPure> maskPureBodies(CompilerInstance& compiler, const std::string& path, std::string& code)
{
    std::vector<MaskedPure> masks;
    if (code.find("Pure") == std::string::npos) return masks;
    auto& sources = compiler.GetSourceManager();
    const auto id = sources.AddSource(path, code);
    const auto& source = sources.GetSource(id);
    Lexer lexer(id, source.buffer, compiler.diag, sources);
    int depth = 0;
    bool pure = false;
    Position func, leftBrace;
    for (;;) {
        auto token = lexer.Next();
        const auto kind = token.kind;
        if (kind == TokenKind::END) break;
        if (depth == 0) {
            if (kind == TokenKind::AT && lexer.LookAhead(1).front().Value() == "Pure") pure = true;
            if (kind == TokenKind::FUNC && pure) func = token.Begin();
            // Contract attributes in [...] may intervene. @Pure(...) is
            // already a token argument and needs no masking.
            if (kind == TokenKind::LPAREN || kind == TokenKind::LCURL) pure = false;
            if (kind == TokenKind::LCURL) leftBrace = token.Begin();
        }
        if (kind == TokenKind::LPAREN || kind == TokenKind::LSQUARE || kind == TokenKind::LCURL) {
            ++depth;
        } else if (kind == TokenKind::RPAREN || kind == TokenKind::RSQUARE || kind == TokenKind::RCURL) {
            if (--depth != 0 || kind != TokenKind::RCURL || func.IsZero()) continue;
            masks.push_back({func, leftBrace, token.End(), sources.GetContentBetween(func, token.End())});
            const auto end = source.PosToOffset(token.Begin());
            for (auto i = source.PosToOffset(leftBrace) + 1; i < end;) {
                const auto nl = Utils::GetLineTerminatorLength(code.data() + i, code.data() + end);
                if (nl) i += nl;
                else code[i++] = ' ';
            }
            func = {};
        }
    }
    return masks;
}

// This name selects the source to read. After Sema, ModelBinding checks
// the resolved interface, its type argument and the actual operator targets.
const std::string& boundName(const Generic& generic)
{
    constexpr auto error = "expected exactly where T <: B<T>";
    if (generic.typeParameters.size() != 1 || generic.genericConstraints.size() != 1) reject(generic, error);
    const auto& bounds = generic.genericConstraints.front()->upperBounds;
    if (bounds.size() != 1) reject(generic, error);
    const auto& bound = *bounds.front();
    if (bound.astKind == ASTKind::REF_TYPE) {
        const auto& ref = static_cast<const RefType&>(bound);
        if (!ref.ref.identifier.IsRaw() && ref.typeArguments.size() == 1) return ref.ref.identifier.Val();
    } else if (bound.astKind == ASTKind::QUALIFIED_TYPE) {
        const auto& ref = static_cast<const QualifiedType&>(bound);
        if (!ref.field.IsRaw() && ref.typeArguments.size() == 1) return ref.field.Val();
    }
    reject(bound, error);
}

// Work on the parser's actual wrappers, before macro loading or conditional
// compilation. Only the executable argument of CallProof is parsed again.
struct Capture {
    CompilerInstance& compiler;
    File& file;
    Macros& macros;
    std::vector<MaskedPure>& masks;
    size_t nextMask = 0;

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

    PureSource pureDeclaration(const Decl& decl, std::vector<Macro> contracts)
    {
        if (decl.astKind == ASTKind::MACRO_EXPAND_DECL) {
            // @Pure(func ... { ... }): exclude trivia outside the declaration
            // so that either spelling yields exactly the same raw payload.
            const auto& args = static_cast<const MacroExpandDecl&>(decl).invocation.args;
            auto significant = [](const Token& t) {
                return t.kind != TokenKind::NL && t.kind != TokenKind::COMMENT;
            };
            auto first = std::find_if(args.begin(), args.end(), significant);
            auto last = std::find_if(args.rbegin(), args.rend(), significant);
            // Regenerated source uses one macro: @Pure(Requires[...] ... func ...).
            // Split on SDK delimiters, not text: payloads may contain nested
            // sequence indices, literals and comments.
            std::string visibility = "internal";
            while (first != args.end() && first->kind != TokenKind::FUNC) {
                if (auto access = visibilityName(first->kind)) {
                    visibility = access;
                    first = std::find_if(first + 1, args.end(), significant);
                    break;
                }
                const auto& id = first->Value();
                if (id != "Requires" && id != "Ensures" && id != "Decreases") {
                    reject(decl, "expected a pure contract or function");
                }
                first = std::find_if(first + 1, args.end(), significant);
                if (first == args.end() || first->kind != TokenKind::LSQUARE) reject(decl, "expected '['");
                const auto start = first->End();
                int depth = 1;
                for (++first; first != args.end(); ++first) {
                    if (first->kind == TokenKind::LSQUARE) ++depth;
                    if (first->kind == TokenKind::RSQUARE && --depth == 0) break;
                }
                if (first == args.end()) reject(decl, "expected ']'");
                contracts.push_back({id, compiler.GetSourceManager().GetContentBetween(start, first->Begin()),
                    start.line, start.column});
                first = std::find_if(first + 1, args.end(), significant);
            }
            if (first == args.end() || first->kind != TokenKind::FUNC || last->kind != TokenKind::RCURL) {
                reject(decl, "expected @Pure(func ... { expression })");
            }
            const auto& start = first->Begin();
            return {{"Pure", compiler.GetSourceManager().GetContentBetween(start, last->End()), start.line, start.column},
                std::move(contracts), std::move(visibility)};
        }
        if (decl.astKind != ASTKind::FUNC_DECL || nextMask == masks.size()) {
            reject(decl, "@Pure requires a function definition");
        }
        auto& mask = masks[nextMask++];
        const auto& body = static_cast<const FuncDecl&>(decl).funcBody;
        if (!decl.annotations.empty() || !body || !body->body ||
            decl.keywordPos != mask.func || body->body->leftCurlPos != mask.leftBrace || decl.end != mask.end) {
            reject(decl, "expected @Pure func ... { expression }");
        }
        return {{"Pure", std::move(mask.payload), mask.func.line, mask.func.column},
            std::move(contracts), functionVisibility(decl)};
    }

    void contracts(OwnedPtr<Decl>& decl)
    {
        std::vector<Macro> attributes;
        bool pure = false;
        while (decl->astKind == ASTKind::MACRO_EXPAND_DECL) {
            auto& call = static_cast<MacroExpandDecl&>(*decl).invocation;
            const auto& id = name(call);
            if (!decl->annotations.empty() || !decl->modifiers.empty() || call.isCompileTimeVisible) {
                reject(*decl, "unexpected annotation or modifier on a verification macro");
            }
            if (id == "Pure") {
                if (pure || call.hasAttr) reject(*decl, "invalid or repeated @Pure");
                pure = true;
                if (call.hasParenthesis) break;
            } else {
                if (call.hasParenthesis || !call.hasAttr ||
                    (id != "Requires" && id != "Ensures" && id != "Given" && id != "Decreases")) {
                    reject(*decl, "expected a verification contract on a function");
                }
                attributes.push_back(capture(*decl, call));
            }
            if (!call.decl) reject(*decl, "expected a function declaration");
            auto inner = std::move(call.decl);
            decl = std::move(inner);
        }
        if (pure) {
            for (const auto& attribute : attributes) {
                if (attribute.name == "Given") reject(*decl, "@Given on a pure function");
            }
            macros.pure.push_back(pureDeclaration(*decl, std::move(attributes)));
            decl.reset();
            return;
        }
        if (attributes.empty()) return;
        if (decl->astKind != ASTKind::FUNC_DECL) reject(*decl, "contract on a non-function");
        macros.nodes.emplace(&*decl, std::move(attributes));
    }

    template<class T> void callProof(OwnedPtr<T>& expr, bool statement = false)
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
        if (compiler.diag.GetErrorCount() || !executable || !parser.Skip(TokenKind::END)) {
            reject(*expr, "@CallProof must wrap exactly one call");
        }
        if (statement && executable->astKind == ASTKind::ASSIGN_EXPR) {
            const auto& setter = static_cast<const AssignExpr&>(*executable);
            if (setter.isCompound || setter.leftValue->astKind != ASTKind::SUBSCRIPT_EXPR) {
                reject(*expr, "expected a plain index setter");
            }
        } else if (executable->astKind != ASTKind::CALL_EXPR && executable->astKind != ASTKind::MEMBER_ACCESS &&
            executable->astKind != ASTKind::SUBSCRIPT_EXPR) {
            reject(*expr, "@CallProof must wrap exactly one call");
        }
        macros.nodes[&*executable].push_back(capture(*expr, call));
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
            macros.nodes[&loop].push_back(capture(*nodes[count], call));
            ++count;
        }
        nodes.erase(nodes.begin(), nodes.begin() + count);
    }

    Macro ghost(const MacroExpandExpr& wrapper)
    {
        const auto& call = wrapper.invocation;
        if (call.hasAttr || call.hasParenthesis || call.isCompileTimeVisible || !wrapper.annotations.empty() ||
            !wrapper.modifiers.empty() || !call.decl || call.decl->astKind != ASTKind::VAR_DECL) {
            reject(wrapper, "expected @Ghost let or var with initializer");
        }
        const auto& local = static_cast<const VarDecl&>(*call.decl);
        if (local.isConst || !local.initializer || !local.annotations.empty() || !local.modifiers.empty()) {
            reject(local, "expected @Ghost let or var with initializer");
        }
        // Remove the entire declaration before Sema. Only SpecChecker binds it.
        const auto& start = local.keywordPos;
        return {name(call), compiler.GetSourceManager().GetContentBetween(start, local.end), start.line, start.column};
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
                const bool isGhost = name(call) == "Ghost";
                if (isGhost || ((name(call) == "Assert" || name(call) == "Proof" || name(call) == "Witness") &&
                    !call.hasAttr && call.hasParenthesis)) {
                    // Check before lowering folds `return if ...` into a tail branch.
                    if (kept && nodes[kept - 1]->astKind == ASTKind::RETURN_EXPR) {
                        reject(*node, "proof step after explicit return");
                    }
                    proofs.push_back(isGhost ? ghost(static_cast<const MacroExpandExpr&>(*node)) : capture(*node, call));
                    continue;
                }
                callProof(node, true);
            }
            // Anchor to the surviving call, never to its discarded wrapper.
            while (pending < proofs.size()) proofs[pending++].before = &*node;
            if (kept != i) nodes[kept] = std::move(node);
            ++kept;
        }
        nodes.resize(kept);
        if (!proofs.empty()) macros.nodes.emplace(&block, std::move(proofs));
    }

    void run()
    {
        if (file.feature) reject(file, "features");
        if (file.package && (file.package->modifier || file.package->hasDoubleColon ||
            file.package->hasMacro || file.package->hasCommon || file.package->hasSpecific)) {
            reject(file, "expected an ordinary package declaration");
        }
        const auto package = file.package ? file.package->GetPackageName() : "";
        // Only executable declarations can introduce the client's symbolic
        // element type. Inspect them after unwrapping their contracts.
        std::string bound;
        for (auto& decl : file.decls) {
            contracts(decl);
            if (!decl || decl->astKind != ASTKind::FUNC_DECL) continue;
            const auto& generic = static_cast<const FuncDecl&>(*decl).funcBody->generic;
            if (!generic) continue;
            if (!bound.empty()) reject(*decl, "expected one executable function in a generic client");
            bound = boundName(*generic);
        }
        if (nextMask != masks.size()) reject(file, "unmatched @Pure body");
        auto& decls = file.decls;
        decls.erase(std::remove_if(decls.begin(), decls.end(), [](const auto& decl) { return !decl; }), decls.end());
        for (const auto& import : file.imports) {
            const auto owner = import->content.GetPrefixPath();
            if (import->modifier || !import->annotations.empty() || import->content.hasDoubleColon ||
                !import->IsImportSingle() || owner.empty() || owner == package || !macros.model.name.empty()) {
                reject(*import, "expected a single contracted class import");
            }
            macros.model = importContracts(owner, import->content.identifier.Val(),
                compiler.invocation.frontendOptions.importPaths, bound);
            macros.model.clientPackage = package;
        }
        if (!macros.model.imported && package != macros.model.package) {
            reject(file, "expected the package of the external model");
        }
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
                case ASTKind::MEMBER_ACCESS: callProof(static_cast<MemberAccess&>(*node).baseExpr); break;
                case ASTKind::SUBSCRIPT_EXPR: {
                    auto& subscript = static_cast<SubscriptExpr&>(*node);
                    callProof(subscript.baseExpr);
                    for (auto& index : subscript.indexExprs) callProof(index);
                    break;
                }
                case ASTKind::UNARY_EXPR: callProof(static_cast<UnaryExpr&>(*node).expr); break;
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

std::string functionVisibility(const Decl& decl)
{
    // Top-level functions default to package access. Never silently discard
    // other modifiers (e.g. foreign) when admitting visibility modifiers.
    if (decl.modifiers.empty()) return "internal";
    if (decl.modifiers.size() == 1) {
        if (auto access = visibilityName(decl.modifiers.begin()->modifier)) return access;
    }
    reject(decl, "expected only a visibility modifier");
}

File* parseAndCapture(CompilerInstance& compiler, Macros& macros)
{
    if (compiler.srcFilePaths.size() != 1) throw std::runtime_error("expected one source file");
    const auto& path = compiler.srcFilePaths.front();
    auto masks = maskPureBodies(compiler, path, compiler.bufferCache.at(path).code);
    if (compiler.diag.GetErrorCount()) return nullptr;
    compiler.loadSrcFilesFromCache = true;
    if (!compiler.CompilerInstance::PerformParse() || compiler.diag.GetErrorCount()) return nullptr;
    const auto& packages = compiler.srcPkgs;
    if (packages.size() != 1) throw std::runtime_error("expected one source package");
    const auto& files = packages.front()->files;
    auto client = std::find_if(files.begin(), files.end(), [&](const auto& f) { return f->filePath == path; });
    if (client == files.end()) throw std::runtime_error("client missing from source package: " + path);
    auto& file = **client;
    Capture{compiler, file, macros, masks}.run();
    return compiler.diag.GetErrorCount() ? nullptr : &file;
}
} // namespace fcj
