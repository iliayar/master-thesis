#pragma once

#include "formal_cangjie.h"

#include <cstddef>
#include <nlohmann/json_fwd.hpp>

namespace fcj {
// Specification syntax never enters the executable AST. Offsets point into
// Macro::payload; types and binding IDs are filled in during resolution.
struct SpecNode {
    std::string kind;
    std::string value;
    std::vector<SpecNode> children;
    size_t offset = 0;
    std::string type;
    int id = 0;
};

SpecNode parseSpec(const Macro& macro);
nlohmann::ordered_json encodeAnnotation(const Macro& macro, nlohmann::ordered_json tree);
[[noreturn]] void specError(const Macro& macro, size_t offset, const std::string& message);

class SpecChecker {
    using Node = Cangjie::AST::Node;
    enum class Origin { Parameter, Local, Given, Witness, Quantified, Let, Var, UserVar };
    struct Symbol {
        std::string name;
        std::string type;
        int id;
        Origin origin;
        const Node* declaration = nullptr;
    };
    struct Contract {
        std::vector<Symbol> entry;
        std::vector<Symbol> outputs;
        std::string result;
    };
    struct PureSignature {
        std::vector<std::string> params;
        std::string result;
        bool generic = false;
    };
    std::unordered_map<std::string, PureSignature> pure;
    const PureSignature* definition = nullptr;
    const Model* model = nullptr;
    std::string stateType;
    bool inMember = false;
    bool checkingModel = false;
    const Intrinsic* boundMember = nullptr;
    std::unordered_map<std::string, std::string> boundResults;
    std::unordered_map<std::string, std::string> fields;
    std::unordered_map<const Node*, Contract> contracts;
    std::vector<Contract> memberContracts;
    const Predicate* predicate = nullptr;
    Contract* current = nullptr;
    std::vector<Symbol> scope;
    int nextId = 1;
    const Macro* macro = nullptr;
    bool inOld = false;
    bool purePostcondition = false;

    [[noreturn]] void fail(const SpecNode& node, const std::string& message) const;
    const Symbol* lookup(const std::string& name) const;
    void bind(SpecNode& node, Origin origin, std::string type);
    bool hasBound() const;
    std::string declaredType(SpecNode& node) const;
    std::string callType(SpecNode& node, const std::string& expected);
    std::string infer(SpecNode& node, const std::string& expected);
    std::string check(SpecNode& node, const std::string& expected = {});
    void proof(SpecNode& node);
    std::string member(SpecNode& node);
    void resource(SpecNode& node, bool outputs = false);
    nlohmann::ordered_json evidence(const Node& call, const Contract& contract, const std::vector<Macro>& macros,
        nlohmann::ordered_json* site);
    void checkClause(SpecNode& node);

public:
    // Register contracts for all functions before visiting any body. The
    // compiler-selected declaration, not a string lookup, identifies a callee.
    nlohmann::ordered_json modelContracts(const Model& external);
    nlohmann::ordered_json pureFunctions(const std::vector<PureSource>& declarations);
    bool hasPure(const std::string& name) const { return pure.count(name); }
    void beginContract(const Node& fn, const std::string& result);
    int variable(const Node& decl, const std::string& name, const std::string& type, bool parameter);
    int reference(const Node& decl, const std::string& name) const;
    nlohmann::ordered_json finishContract(const std::vector<Macro>& macros);
    void beginBody(const Node& fn);
    nlohmann::ordered_json witness(const Macro& annotation);
    bool hasOutputs() const { return !current->outputs.empty(); }
    void checkExits(const Node& fn, nlohmann::ordered_json& body, nlohmann::ordered_json* sites) const;
    size_t depth() const { return scope.size(); }
    void leave(size_t depth) { scope.resize(depth); }
    nlohmann::ordered_json clause(const Macro& annotation);
    nlohmann::ordered_json call(const Node& call, const Node& callee, const std::vector<Macro>& macros,
        nlohmann::ordered_json* site);
    nlohmann::ordered_json memberCall(const Node& call, size_t index, const std::vector<Macro>& macros,
        nlohmann::ordered_json* site);
};
} // namespace fcj
