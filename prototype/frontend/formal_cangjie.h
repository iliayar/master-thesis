#pragma once

#include <cstdint>
#include <ostream>
#include <string>
#include <variant>
#include <vector>

namespace fcj {
// v1: positional Int64 parameters occupy the first slots. Each instruction
// defines the next slot, so a reference can only point backwards.
struct Slot { size_t index; };
using Value = std::variant<Slot, int64_t>;
enum class Op { Add, Sub };
struct Step {
    Op op;
    Value left, right;
};
struct Function {
    std::string name;
    size_t arity;
    std::vector<Step> steps;
    Value result;
};
using Program = std::vector<Function>;

inline std::ostream& operator<<(std::ostream& out, const Value& value)
{
    if (auto slot = std::get_if<Slot>(&value)) return out << "\"v" << slot->index << '"';
    return out << std::get<int64_t>(value);
}

// Only ASCII identifiers from the frontend and fixed tags enter JSON strings.
inline void writeJson(std::ostream& out, const Program& program)
{
    out << "{\"version\":1,\"functions\":[";
    for (size_t i = 0; i < program.size(); ++i) {
        if (i) out << ',';
        const auto& fn = program[i];
        out << "\n  {\"name\":\"" << fn.name << "\",\"arity\":" << fn.arity << ",\"steps\":[";
        for (size_t j = 0; j < fn.steps.size(); ++j) {
            if (j) out << ',';
            const auto& step = fn.steps[j];
            switch (step.op) {
                case Op::Add: out << "[\"add\","; break;
                case Op::Sub: out << "[\"sub\","; break;
            }
            out << step.left << ',' << step.right << ']';
        }
        out << "],\"result\":" << fn.result << '}';
    }
    out << "\n]}\n";
}
} // namespace fcj
