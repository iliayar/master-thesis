#pragma once

#include <iosfwd>

namespace Cangjie::AST {
struct File;
struct Node;
}

namespace fcj {
[[noreturn]] void reject(const Cangjie::AST::Node& node, const char* message);
void writeJson(std::ostream& out, const Cangjie::AST::File& file);
}
