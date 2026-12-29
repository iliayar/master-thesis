# From the repository root: nix develop -c make -C prototype check
# The binary SDK lacks frontend headers. Use one compiler build for headers,
# libcangjie-lsp, modules and cjc rather than mixing incompatible versions.
ifeq ($(wildcard $(CANGJIE_HOME)/include/cangjie/Frontend/CompilerInstance.h),)
CANGJIE_HOME := $(abspath ../../Cangjie/cangjie_compiler/output)
endif
export CANGJIE_HOME
SDK_LIB := $(CANGJIE_HOME)/tools/lib
export LD_LIBRARY_PATH := $(CANGJIE_HOME)/runtime/lib/linux_$(shell uname -m)_cjnative:$(SDK_LIB)$(if $(LD_LIBRARY_PATH),:$(LD_LIBRARY_PATH))

INPUT ?= examples/arithmetic.cj
BASE := build/$(basename $(notdir $(INPUT)))
JAVA := java -XX:ActiveProcessorCount=2
BACKEND := $(JAVA) -cp "build/classes:$(VIPER_JAR)" fcj.Main

.PHONY: translate verify check harness-env
translate: build/cj2fcj build/classes/fcj/Main.class
	rm -f "$(BASE).vpr"
	build/cj2fcj "$(INPUT)" > "$(BASE).fcj.json"
	$(BACKEND) "$(BASE).fcj.json" "$(BASE).cj" "$(BASE).vpr"

# Silicon recursively evaluates quantified invariants and termination checks.
SILICON := $(JAVA) -Xss16m -cp "$(VIPER_JAR)" viper.silicon.SiliconRunner
verify: translate
	$(SILICON) --z3Exe "$$(command -v z3)" "$(BASE).vpr"

check: build/cj2fcj build/classes/fcj/Main.class
	bash check.sh

# Keep the compiler build and runtime environment identical for harness.py.
harness-env: build/cj2fcj build/classes/fcj/Main.class
	@printf '%s\n' "$$CANGJIE_HOME" "$$LD_LIBRARY_PATH"

build/cj2fcj: frontend/main.cpp frontend/macros.cpp frontend/lowering.cpp frontend/spec_parser.cpp frontend/spec.cpp \
             frontend/formal_cangjie.h frontend/spec.h $(SDK_LIB)/libcangjie-lsp.so
	mkdir -p build
	$(CXX) $(CXXFLAGS) -std=c++17 -DCANGJIE_CODEGEN_CJNATIVE_BACKEND -isystem "$(CANGJIE_HOME)/include" \
		$(filter %.cpp,$^) -L"$(SDK_LIB)" -Wl,-rpath,"$(SDK_LIB)" -lcangjie-lsp -pthread -ldl -o $@

# The pinned ViperServer assembly contains Silver, spray-json and scalac.
build/classes/fcj/Main.class: $(wildcard backend/*.scala) $(VIPER_JAR)
	@test -f "$(VIPER_JAR)" || { echo 'Set VIPER_JAR or enter nix develop' >&2; exit 1; }
	mkdir -p build/classes
	$(JAVA) -cp "$(VIPER_JAR)" scala.tools.nsc.Main -classpath "$(VIPER_JAR)" -d build/classes backend/*.scala
