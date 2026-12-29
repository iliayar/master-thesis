#include "formal_cangjie.h"

#include "cangjie/Lex/Lexer.h"
#include "cangjie/Utils/FileUtil.h"

#include <algorithm>
#include <stdexcept>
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

    [[noreturn]] void error(const std::string& message) const
    {
        const auto& pos = token.Begin();
        throw std::runtime_error(path + ':' + std::to_string(pos.line) + ':' + std::to_string(pos.column) +
            ": invalid external model: " + message);
    }

    void advance()
    {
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
} // namespace fcj
