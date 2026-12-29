#include "formal_cangjie.h"

#include "cangjie/Frontend/CompilerInstance.h"
#include "cangjie/Utils/Utils.h"

#include <filesystem>
#include <iostream>
#include <stdexcept>

namespace {
using namespace Cangjie;
using namespace Cangjie::AST;

class Frontend final : public CompilerInstance {
public:
    using CompilerInstance::CompilerInstance;
    fcj::Macros macros;
    File* source = nullptr;

    bool PerformParse() override
    {
        source = fcj::parseAndCapture(*this, macros);
        return source != nullptr;
    }
};

void translate(const std::string& path, const char** envp, const std::string& mode)
{
    SourceManager sources;
    DiagnosticEngine diagnostics;
    diagnostics.SetSourceManager(&sources);
    CompilerInvocation invocation;
    auto& options = invocation.frontendOptions;
    options.ReadPathsFromEnvironmentVars(Utils::StringifyEnvironmentPointer(envp));
    if (!options.environment.cangjieHome) throw std::runtime_error("set CANGJIE_HOME to the compiler SDK");
    options.cangjieHome = *options.environment.cangjieHome;
    options.executablePath = options.cangjieHome + "/bin/cjc-frontend";
    if (!invocation.ParseArgs({options.executablePath, "--output-type=staticlib", std::filesystem::absolute(path).string()})) {
        throw std::runtime_error("invalid compiler arguments");
    }
    Frontend compiler(invocation, diagnostics);
    if (!compiler.Compile(CompileStage::SEMA) || diagnostics.GetErrorCount() != 0) {
        throw std::runtime_error("Cangjie compilation failed");
    }
    fcj::writeJson(std::cout, *compiler.source, compiler.macros, mode == "--proofs" ? &std::cin : nullptr,
        mode == "--inspect");
}
} // namespace

int main(int argc, const char** argv, const char** envp)
{
    const std::string mode = argc == 3 ? argv[1] : "";
    if (argc != 2 && (mode != "--inspect" && mode != "--proofs")) {
        std::cerr << "usage: cj2fcj [--inspect|--proofs] source.cj\n";
        return 2;
    }
    try {
        translate(argv[argc - 1], envp, mode);
    } catch (const std::exception& error) {
        std::cerr << argv[argc - 1] << ':' << error.what() << '\n';
        return 1;
    }
    return 0;
}
