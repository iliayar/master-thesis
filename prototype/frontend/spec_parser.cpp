#include "spec.h"

#include <string_view>
#include <utility>

namespace fcj {
namespace {
using std::string_view;

// Move subtrees into place: an initializer_list would copy each operand.
template<class... Children>
SpecNode node(size_t offset, string_view kind, string_view value = {}, Children&&... children)
{
    SpecNode result{std::string(kind), std::string(value), {}, offset, {}, 0};
    result.children.reserve(sizeof...(children));
    (result.children.push_back(std::move(children)), ...);
    return result;
}

bool digit(char c)
{
    return c >= '0' && c <= '9';
}

bool nameStart(char c)
{
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_';
}

bool namePart(char c)
{
    return nameStart(c) || digit(c);
}

struct Parser {
    const Macro& macro;
    string_view source;
    size_t pos = 0;

    char peek(size_t ahead = 0) const
    {
        return pos + ahead < source.size() ? source[pos + ahead] : '\0';
    }

    bool starts(string_view text) const
    {
        return source.substr(pos, text.size()) == text;
    }

    void trivia()
    {
        while (pos < source.size()) {
            if (peek() == ' ' || peek() == '\t' || peek() == '\r' || peek() == '\n') {
                ++pos;
            } else if (starts("//")) {
                pos += 2;
                while (pos < source.size() && peek() != '\n' && peek() != '\r') ++pos;
            } else if (starts("/*")) {
                const size_t start = pos;
                pos += 2;
                size_t depth = 1;
                while (depth) {
                    if (pos == source.size()) specError(macro, start, "unterminated block comment");
                    if (starts("/*")) {
                        ++depth;
                        pos += 2;
                    } else if (starts("*/")) {
                        --depth;
                        pos += 2;
                    } else {
                        ++pos;
                    }
                }
            } else {
                break;
            }
        }
    }

    // Match punctuation in context (e.g. a generic '>' just before assignment),
    // but never split a keyword from the beginning of a longer identifier.
    bool take(string_view text)
    {
        if (!starts(text) || (nameStart(text.front()) && namePart(peek(text.size())))) return false;
        pos += text.size();
        trivia();
        return true;
    }

    void expect(string_view text)
    {
        if (!take(text)) specError(macro, pos, "expected '" + std::string(text) + "'");
    }

    string_view identifier()
    {
        if (!nameStart(peek())) specError(macro, pos, "expected identifier");
        const size_t start = pos++;
        while (namePart(peek())) ++pos;
        auto name = source.substr(start, pos - start);
        for (auto reserved : {"true", "false", "forall", "exists", "unfolding", "in", "if", "else",
                 "while", "let", "var", "assert", "fold", "unfold", "apply", "package", "inhale", "assume", "exhale"}) {
            if (name == reserved) specError(macro, start, "unexpected keyword '" + std::string(name) + "'");
        }
        trivia();
        return name;
    }

    void typeName(std::string& type)
    {
        type += identifier();
        while (take(".")) {
            type += '.';
            type += identifier();
        }
        if (take("<")) {
            type += '<';
            typeName(type);
            while (take(",")) {
                type += ',';
                typeName(type);
            }
            expect(">");
            type += '>';
            if (take(".")) {
                type += '.';
                type += identifier();
            }
        }
    }

    void binders(SpecNode& parent)
    {
        do {
            const size_t start = pos;
            auto binder = node(start, "binder", identifier());
            expect(":");
            typeName(binder.type);
            parent.children.push_back(std::move(binder));
        } while (take(","));
    }

    SpecNode number()
    {
        auto result = node(pos, "number");
        for (;;) {
            while (digit(peek())) result.value += source[pos++];
            if (peek() != '_') break;
            ++pos;
            if (!digit(peek())) specError(macro, pos, "expected digit after '_'");
        }
        if (nameStart(peek())) specError(macro, pos, "invalid decimal literal");
        // Canonical decimal spelling without narrowing to a machine integer.
        if (result.value.front() == '0') {
            auto first = result.value.find_first_not_of('0');
            result.value.erase(0, first == std::string::npos ? result.value.size() - 1 : first);
        }
        trivia();
        return result;
    }

    SpecNode stringLiteral()
    {
        const size_t start = pos++;
        while (peek() != '"') {
            if (pos == source.size() || peek() == '\n' || peek() == '\r') {
                specError(macro, start, "unterminated string literal");
            }
            if (peek() == '\\') {
                if (string_view("nrt0\\\"").find(peek(1)) == string_view::npos) {
                    specError(macro, pos, "invalid string escape");
                }
                ++pos;
            }
            ++pos;
        }
        ++pos;
        auto result = node(start, "string", source.substr(start, pos - start));
        trivia();
        return result;
    }

    SpecNode condition()
    {
        expect("(");
        auto guard = expression();
        expect(")");
        return guard;
    }

    void expressions(SpecNode& parent)
    {
        do {
            parent.children.push_back(expression());
        } while (take(","));
    }

    SpecNode atom()
    {
        const size_t start = pos;
        for (auto quantifier : {"forall", "exists"}) {
            if (take(quantifier)) {
                auto result = node(start, quantifier);
                binders(result);
                expect("::");
                while (result.kind == "forall" && take("{")) {
                    auto group = node(pos, "trigger");
                    expressions(group);
                    expect("}");
                    result.children.push_back(std::move(group));
                }
                result.children.push_back(expression());
                return result;
            }
        }
        if (take("unfolding")) {
            auto predicate = expression();
            expect("in");
            return node(start, "unfolding", {}, std::move(predicate), expression());
        }
        if (take("if")) {
            auto guard = condition();
            expect("{");
            auto yes = expression();
            expect("}");
            expect("else");
            expect("{");
            auto no = expression();
            expect("}");
            return node(start, "ifExpr", {}, std::move(guard), std::move(yes), std::move(no));
        }
        if (digit(peek())) return number();
        if (peek() == '"') return stringLiteral();
        if (take("true")) return node(start, "bool", "true");
        if (take("false")) return node(start, "bool", "false");
        if (nameStart(peek())) {
            auto name = identifier();
            // The prototype imports one element specialization. Commit to a
            // static selection only at ">.": otherwise '<' is comparison.
            const auto saved = pos;
            if (take("<") && nameStart(peek())) {
                const auto first = pos;
                while (namePart(peek())) ++pos;
                auto arg = source.substr(first, pos - first);
                trivia();
                if (take(">") && starts(".")) {
                    return node(start, "type", std::string(name) + "<" + std::string(arg) + ">");
                }
            }
            pos = saved;
            return node(start, "ref", name);
        }
        if (take("(")) {
            if (take(")")) return node(start, "unit");
            auto inner = expression();
            expect(")");
            return inner;
        }
        if (take("[")) {
            auto sequence = node(start, "sequence");
            if (!take("]")) {
                expressions(sequence);
                expect("]");
            }
            return sequence;
        }
        specError(macro, pos, "expected expression");
    }

    SpecNode postfix()
    {
        auto base = atom();
        for (;;) {
            const size_t start = pos;
            if (!starts("..") && take(".")) {
                base = node(start, "select", identifier(), std::move(base));
            } else if (take("[")) {
                auto index = expression();
                if (take(":=")) base = node(start, "update", {}, std::move(base), std::move(index), expression());
                else if (take("..")) base = node(start, "range", {}, std::move(base), std::move(index), expression());
                else base = node(start, "index", {}, std::move(base), std::move(index));
                expect("]");
            } else if (take("(")) {
                base = node(start, "call", {}, std::move(base));
                if (!take(")")) {
                    expressions(base);
                    expect(")");
                }
            } else {
                return base;
            }
        }
    }

    SpecNode unary()
    {
        const size_t start = pos;
        for (auto op : {"!", "-", "+"}) {
            if (take(op)) return node(start, "unary", op, unary());
        }
        return postfix();
    }

    struct Operator {
        string_view text;
        int precedence;
        bool rightAssociative = false;
    };

    Operator binaryOperator() const
    {
        // Longer spellings must precede their prefixes, regardless of precedence.
        static constexpr Operator operators[] = {
            {"==>", 1, true}, {"--*", 2, true}, {"||", 3}, {"&&", 4},
            {"==", 5}, {"!=", 5}, {"=", 5}, {"<=", 6}, {">=", 6}, {"<", 6}, {">", 6},
            {"++", 7}, {"+", 7}, {"-", 7}, {"*", 8}, {"/", 8}, {"%", 8},
        };
        for (auto op : operators) {
            if (starts(op.text)) return op;
        }
        return {};
    }

    SpecNode expression(int minimum = 1)
    {
        auto left = unary();
        for (;;) {
            auto op = binaryOperator();
            if (op.precedence < minimum) return left;
            const size_t start = pos;
            pos += op.text.size();
            trivia();
            auto right = expression(op.rightAssociative ? op.precedence : op.precedence + 1);
            left = node(start, "binary", op.text, std::move(left), std::move(right));
        }
    }

    void assignmentSign()
    {
        if (starts("==") || starts("=>")) specError(macro, pos, "expected assignment '='");
        expect("=");
    }

    void values(SpecNode& parent, string_view kind)
    {
        do {
            const size_t start = pos;
            auto formal = identifier();
            assignmentSign();
            parent.children.push_back(node(start, kind, formal, expression()));
        } while (take(","));
    }

    SpecNode evidence()
    {
        auto result = node(pos, "evidence");
        if (take("given")) {
            values(result, "input");
            if (!take(";")) return result;
        }
        expect("bind");
        do {
            const size_t start = pos;
            auto output = identifier();
            expect("as");
            const size_t alias = pos;
            result.children.push_back(node(start, "bind", output, node(alias, "binder", identifier())));
        } while (take(","));
        return result;
    }

    SpecNode statement()
    {
        const size_t start = pos;
        if (take("if")) {
            auto guard = condition();
            auto branch = node(start, "if", {}, std::move(guard), proof(true));
            if (take("else")) branch.children.push_back(proof(true));
            return branch;
        }
        if (take("while")) {
            auto guard = condition();
            return node(start, "while", {}, std::move(guard), proof(true));
        }
        if (take("package")) {
            auto wand = expression();
            return node(start, "package", {}, std::move(wand), proof(true));
        }
        for (auto kind : {"let", "var"}) {
            if (take(kind)) {
                auto decl = node(start, kind, identifier());
                if (take(":")) typeName(decl.type);
                assignmentSign();
                decl.children.push_back(expression());
                return decl;
            }
        }
        for (auto action : {"assert", "fold", "unfold", "apply"}) {
            if (take(action)) return node(start, action, {}, expression());
        }
        auto target = postfix();
        // A grouped reference (x) is an expression, not an assignment target.
        if (target.kind == "ref" && target.offset == start) {
            assignmentSign();
            target.kind = "assign";
            target.children.push_back(expression());
            return target;
        }
        if (target.kind != "call") specError(macro, start, "expected proof statement");
        return node(start, "invoke", {}, std::move(target));
    }

    SpecNode proof(bool nested)
    {
        auto result = node(pos, "proof");
        if (nested) {
            expect("{");
            if (take("}")) return result;
            if (take(";")) {
                expect("}");
                return result;
            }
        }
        do {
            result.children.push_back(statement());
        } while (take(";") && (nested ? peek() != '}' : pos != source.size()));
        if (nested) expect("}");
        return result;
    }

    SpecNode pureFunction()
    {
        // A proof edit supplies the whole @Pure payload, including contracts.
        // Keep contracts separate from parameters and the expression body.
        auto contracts = node(pos, "contracts");
        while (!macro.agentSite.empty() && !starts("func")) {
            const auto start = pos;
            auto name = identifier();
            expect("[");
            if (name == "Decreases") {
                auto measure = node(start, "decreases");
                expressions(measure);
                contracts.children.push_back(node(start, "contract", name, std::move(measure)));
            } else if (name == "Requires" || name == "Ensures") {
                contracts.children.push_back(node(start, "contract", name, expression()));
            } else specError(macro, start, "expected a pure contract or function");
            expect("]");
        }
        expect("func");
        const auto start = pos;
        auto function = node(start, "pure", identifier());
        string_view parameter, bound;
        if (take("<")) {
            parameter = identifier();
            expect(">");
        }
        expect("(");
        if (!take(")")) {
            binders(function);
            expect(")");
        }
        expect(":");
        typeName(function.type);
        if (!parameter.empty()) {
            expect("where");
            expect(parameter);
            expect("<:");
            bound = identifier();
            expect("<");
            expect(parameter);
            expect(">");
        }
        expect("{");
        function.children.push_back(expression());
        function.children.push_back(std::move(contracts));
        if (!parameter.empty()) {
            auto binder = node(start, "typeParameter", parameter);
            binder.type = bound;
            function.children.push_back(std::move(binder));
        }
        expect("}");
        return function;
    }

    SpecNode payload()
    {
        const auto& name = macro.name;
        if (name == "Given") {
            auto result = node(pos, "given");
            binders(result);
            return result;
        }
        if (name == "Decreases") {
            auto result = node(pos, "decreases");
            expressions(result);
            return result;
        }
        if (name == "Pure") return pureFunction();
        if (name == "CallProof") return evidence();
        if (name == "Witness") {
            auto result = node(pos, "witness");
            values(result, "output");
            return result;
        }
        if (name == "Ghost") {
            auto decl = statement();
            if (decl.kind != "let" && decl.kind != "var") specError(macro, 0, "expected a ghost local");
            return node(0, "proof", {}, std::move(decl));
        }
        if (name == "Proof") return proof(false);
        if (name == "Predicate" || name == "Observation" || name == "Requires" || name == "Ensures" ||
            name == "Invariant" || name == "Assert") {
            return expression();
        }
        specError(macro, 0, "unknown macro @" + name);
    }
};
} // namespace

SpecNode parseSpec(const Macro& macro)
{
    Parser parser{macro, macro.payload};
    parser.trivia();
    auto tree = parser.payload();
    if (parser.pos != macro.payload.size()) specError(macro, parser.pos, "unexpected trailing input");
    return tree;
}
} // namespace fcj
