#include "formal_cangjie.h"

#include "cangjie/Frontend/CompilerInstance.h"
#include "cangjie/Utils/Utils.h"
#include "cangjie/Utils/ConstantsUtils.h"
#include "cangjie/Utils/FileUtil.h"

#include <algorithm>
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

std::string readSource(const std::string& path)
{
    std::string reason;
    auto code = FileUtil::ReadFileContent(path, reason);
    if (!code) throw std::runtime_error(reason);
    return std::move(*code);
}

void loadPackage(Frontend& compiler, const std::string& package, const std::vector<std::string>& roots)
{
    // Use cjc's module-qualified and flat .cjo layouts for model files.
    const auto model = FileUtil::FindSerializationFile(package, ".model.cj", roots);
    if (model.empty()) throw std::runtime_error("model for " + package + " not found on --import-path");
    compiler.macros.model = fcj::parseModel(model);
    if (compiler.macros.model.package != package) {
        throw std::runtime_error(model + ": expected package " + package + ", got " + compiler.macros.model.package);
    }

    // Package-private intrinsics require source declarations, not public .cjo
    // exports. Use the first matching source tree; never merge two versions.
    auto relative = package;
    std::replace(relative.begin(), relative.end(), '.', '/');
    for (const auto& root : roots) {
        const auto dir = std::filesystem::path(root) / relative;
        if (!std::filesystem::is_directory(dir)) continue;
        bool found = false;
        for (const auto& entry : std::filesystem::directory_iterator(dir)) {
            const auto& path = entry.path();
            if (path.extension() != ".cj" || path.stem().extension() == ".model" || !entry.is_regular_file()) continue;
            auto file = std::filesystem::canonical(path).string();
            if (compiler.bufferCache.count(file)) continue;
            auto code = readSource(file);
            // The checked client is already cached above. Remove library
            // predicates, observations and contracts before package-private Sema.
            if (package == CORE_PACKAGE_NAME && (code.find("Predicate") != std::string::npos ||
                code.find("Pure") != std::string::npos || code.find("Requires") != std::string::npos ||
                code.find("Ensures") != std::string::npos)) {
                code = fcj::eraseAnnotations(file, std::move(code));
            }
            compiler.bufferCache.emplace(file, std::move(code));
            found = true;
        }
        if (!found) continue;
        std::cerr << "Using " << package << " sources from " << dir.string()
                  << "; assuming intrinsic contracts from " << model << '\n';
        return;
    }
    throw std::runtime_error("sources for " + package + " not found on --import-path (expected " + relative + ")");
}

void translate(const std::string& path, const char** envp, const std::string& mode,
    const std::vector<std::string>& roots)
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
    auto code = readSource(path);
    const auto package = fcj::sourcePackage(path, code);
    std::vector<std::string> args{options.executablePath, "--output-type=staticlib"};
    for (const auto& root : roots) {
        args.emplace_back("--import-path");
        args.push_back(root);
    }
    if (package == CORE_PACKAGE_NAME) args.emplace_back("--no-prelude");
    args.push_back(path);
    if (!invocation.ParseArgs(args)) {
        throw std::runtime_error("invalid compiler arguments");
    }
    Frontend compiler(invocation, diagnostics);
    compiler.bufferCache.emplace(path, std::move(code));
    if (package == CORE_PACKAGE_NAME || (!package.empty() &&
        !FileUtil::FindSerializationFile(package, ".model.cj", options.importPaths).empty())) {
        loadPackage(compiler, package, options.importPaths);
    }
    if (!compiler.Compile(CompileStage::SEMA) || diagnostics.GetErrorCount() != 0) {
        throw std::runtime_error("Cangjie compilation failed");
    }
    fcj::writeJson(std::cout, *compiler.source, compiler.macros, mode == "--proofs" ? &std::cin : nullptr,
        mode == "--inspect");
}
} // namespace

int main(int argc, const char** argv, const char** envp)
{
    std::string mode, path;
    std::vector<std::string> roots;
    for (int i = 1; i < argc; ++i) {
        const std::string arg = argv[i];
        if (arg == "--import-path" && i + 1 < argc) roots.emplace_back(argv[++i]);
        else if ((arg == "--inspect" || arg == "--proofs" || arg == "--erase-annotations") && mode.empty()) mode = arg;
        else if (!arg.empty() && arg.front() != '-' && path.empty()) path = arg;
        else {
            path.clear();
            break;
        }
    }
    if (path.empty()) {
        std::cerr << "usage: cj2fcj [--inspect|--proofs|--erase-annotations] [--import-path dir]... source.cj\n";
        return 2;
    }
    try {
        if (mode == "--erase-annotations") {
            std::cout << fcj::eraseAnnotations(path, readSource(path));
        } else {
            translate(std::filesystem::canonical(path).string(), envp, mode, roots);
        }
    } catch (const std::exception& error) {
        std::cerr << path << ": " << error.what() << '\n';
        return 1;
    }
    return 0;
}
