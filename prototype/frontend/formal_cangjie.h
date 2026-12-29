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

struct Macros {
    std::unordered_map<const Cangjie::AST::Node*, std::vector<Macro>> nodes;
    std::vector<PureSource> pure;
};

std::string functionVisibility(const Cangjie::AST::Decl& decl);
Cangjie::AST::File* parseAndCapture(Cangjie::CompilerInstance& compiler, Macros& macros);
void writeJson(std::ostream& out, const Cangjie::AST::File& file, Macros& macros,
    std::istream* request, bool inspect);
}
