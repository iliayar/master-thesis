#pragma once

#include <iosfwd>
#include <string>
#include <unordered_map>
#include <vector>

namespace Cangjie { class CompilerInstance; }

namespace Cangjie::AST {
struct Decl;
struct File;
struct Node;
}

namespace fcj {
[[noreturn]] void reject(const Cangjie::AST::Node& node, const char* message);

struct Macro {
    std::string name;
    std::string payload;
    int line;
    int column;
    // For proof steps in a block, nullptr denotes the end of that block.
    const Cangjie::AST::Node* before = nullptr;
    // Empty for source annotations. Only ProofSites assigns a replay target.
    std::string agentSite;
};
struct PureSource {
    Macro declaration;
    std::vector<Macro> contracts;
    std::string visibility;
};

struct Parameter {
    std::string name, type;
};

struct Intrinsic {
    std::string name, result;
    std::vector<Parameter> params;
    std::vector<Macro> contracts;
};

struct Model {
    std::string package, name, generic, type;
    std::vector<Parameter> fields;
    std::vector<Intrinsic> intrinsics;
};

std::string sourcePackage(const std::string& path, const std::string& code);
Model parseModel(const std::string& path);

struct Macros {
    std::unordered_map<const Cangjie::AST::Node*, std::vector<Macro>> nodes;
    std::vector<PureSource> pure;
    Model model;
};

std::string functionVisibility(const Cangjie::AST::Decl& decl);
Cangjie::AST::File* parseAndCapture(Cangjie::CompilerInstance& compiler, Macros& macros);
void writeJson(std::ostream& out, const Cangjie::AST::File& file, Macros& macros,
    std::istream* request, bool inspect);
}
