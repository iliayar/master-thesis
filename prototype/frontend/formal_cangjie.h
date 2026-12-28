#pragma once

#include <iosfwd>
#include <string>
#include <unordered_map>
#include <vector>

namespace Cangjie { class CompilerInstance; }

namespace Cangjie::AST {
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
};
using Macros = std::unordered_map<const Cangjie::AST::Node*, std::vector<Macro>>;

void captureMacros(Cangjie::CompilerInstance& compiler, Cangjie::AST::File& file, Macros& macros);
void writeJson(std::ostream& out, const Cangjie::AST::File& file, Macros& macros);
}
