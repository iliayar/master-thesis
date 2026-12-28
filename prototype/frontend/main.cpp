#include "formal_cangjie.h"

#include "cangjie/AST/Walker.h"
#include "cangjie/Frontend/CompilerInstance.h"
#include "cangjie/Utils/Utils.h"

#include <filesystem>
#include <iostream>
#include <stdexcept>

namespace {
using namespace Cangjie;
using namespace Cangjie::AST;

using fcj::reject;

class Frontend final : public CompilerInstance {
public:
    using CompilerInstance::CompilerInstance;

    File& source()
    {
        auto packages = GetSourcePackages();
        if (packages.size() != 1 || packages.front()->files.size() != 1) {
            throw std::runtime_error("expected one source file");
        }
        return *packages.front()->files.front();
    }

    bool PerformParse() override
    {
        if (!CompilerInstance::PerformParse()) return false;
        auto& file = source();
        if (file.feature || file.package || !file.imports.empty() || file.hasMacro) {
            reject(file, "features, packages, imports or macros");
        }
        // TODO: retain verification annotations and their targets before expansion.
        // In particular, do not let conditional compilation silently remove declarations.
        Walker(&file, [](Ptr<Node> node) {
            if (node->astKind == ASTKind::ANNOTATION || node->IsMacroCallNode()) {
                reject(*node, "annotation or macro");
            }
            return VisitAction::WALK_CHILDREN;
        }).Walk();
        return true;
    }
};

void translate(const std::string& path, const char** envp)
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
    fcj::writeJson(std::cout, compiler.source());
}
} // namespace

int main(int argc, const char** argv, const char** envp)
{
    if (argc != 2) {
        std::cerr << "usage: cj2fcj source.cj\n";
        return 2;
    }
    try {
        translate(argv[1], envp);
    } catch (const std::exception& error) {
        std::cerr << argv[1] << ':' << error.what() << '\n';
        return 1;
    }
    return 0;
}
