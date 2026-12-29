# From the repository root: nix develop -c make -C prototype check
# The binary SDK lacks frontend headers. Use one compiler build for headers,
# libcangjie-lsp, modules and cjc rather than mixing incompatible versions.
ifeq ($(wildcard $(CANGJIE_HOME)/include/cangjie/Frontend/CompilerInstance.h),)
CANGJIE_HOME := $(abspath ../../Cangjie/cangjie_compiler/output)
endif
export CANGJIE_HOME
SDK_LIB := $(CANGJIE_HOME)/tools/lib
TARGET := linux_$(shell uname -m)_cjnative
export LD_LIBRARY_PATH := $(CANGJIE_HOME)/runtime/lib/$(TARGET):$(SDK_LIB)$(if $(LD_LIBRARY_PATH),:$(LD_LIBRARY_PATH))

INPUT ?= examples/arithmetic.cj
# Like cjc: one --import-path per root. For package std.core the model is
# std/std.core.model.cj and the private declarations are in std/core/*.cj.
STDLIB_ROOT ?= stdlib
MODULES := build/modules
IMPORT_PATHS ?= models $(STDLIB_ROOT) $(MODULES)
IMPORT_FLAGS = $(foreach root,$(IMPORT_PATHS),--import-path "$(root)")
BASE := build/$(basename $(notdir $(INPUT)))
JAVA := java -XX:ActiveProcessorCount=2
BACKEND := $(JAVA) -cp "build/classes:$(VIPER_JAR)" fcj.Main

.PHONY: translate verify erase erase-annotations check harness-env stdlib
translate: build/cj2fcj build/classes/fcj/Main.class stdlib
	rm -f "$(BASE).vpr"
	$(if $(wildcard $(basename $(INPUT)).proof.json),python3 harness.py --replay,build/cj2fcj) $(IMPORT_FLAGS) "$(INPUT)" > "$(BASE).fcj.json"
	$(BACKEND) "$(BASE).fcj.json" "$(BASE).cj" "$(BASE).vpr"

erase: translate
	$(BACKEND) --erase < "$(BASE).fcj.json" > "$(BASE).erased.cj"

# For unverified native library and research sources only. Verified clients
# use `erase` above, which always goes through the checked FormalCangjie tree.
erase-annotations: build/cj2fcj
	@build/cj2fcj --erase-annotations "$(INPUT)"

# Build the packages used by the prototype from the local source tree. Put
# both the .cjo files and the native archives ahead of the installed SDK.
packages = $(foreach p,$1,$(MODULES)/std/std.$p.cjo $(MODULES)/std/libcangjie-std-$p.a)
stdlib: $(call packages,collection)

build/native/%.cj: $(STDLIB_ROOT)/%.cj build/cj2fcj
	@mkdir -p $(@D)
	@build/cj2fcj --erase-annotations "$<" > "$@.tmp" && mv "$@.tmp" "$@"

# Like the SDK build, bundle native primitives (including type metadata)
# with our own Cangjie object, never with the SDK's Cangjie implementation.
ffi = $(CANGJIE_HOME)/lib/$(TARGET)/libcangjie-std-$1FFI.a
native = $(patsubst $(STDLIB_ROOT)/%,build/native/%,$(wildcard $(STDLIB_ROOT)/std/$1/*.cj))
.DELETE_ON_ERROR:
define std_package
$(call packages,$1) &: Makefile $(STDLIB_ROOT)/std/$1 $(call native,$1) $(call packages,$2) $(if $3,$(call ffi,$1))
	@mkdir -p $(MODULES)/std
	"$(CANGJIE_HOME)/bin/cjc" --output-type=staticlib --output-dir "$(MODULES)/std" \
		$(if $2,--import-path "$(MODULES)",--no-prelude) \
		$$(filter %.cj,$$^) -o "libcangjie-std-$1.a"
	$(if $3,@printf '%s\n' 'open $(MODULES)/std/libcangjie-std-$1.a' 'addlib $(call ffi,$1)' save end | $(AR) -M)
	@test -s "$(MODULES)/std/std.$1.cjo" && test -s "$(MODULES)/std/libcangjie-std-$1.a"
endef
$(eval $(call std_package,core,,ffi))
$(eval $(call std_package,math,core,ffi))
$(eval $(call std_package,collection,math))

# Silicon recursively evaluates quantified invariants and termination checks.
SILICON := $(JAVA) -Xss16m -cp "$(VIPER_JAR)" viper.silicon.SiliconRunner
verify: translate
	$(SILICON) --z3Exe "$$(command -v z3)" "$(BASE).vpr"

check: build/cj2fcj build/classes/fcj/Main.class stdlib
	bash check.sh "$(STDLIB_ROOT)" "$(abspath $(MODULES))"

# Keep the compiler build and runtime environment identical for harness.py.
harness-env: build/cj2fcj build/classes/fcj/Main.class stdlib
	@printf '%s\n' "$(abspath $(IMPORT_PATHS))" "$$CANGJIE_HOME" "$$LD_LIBRARY_PATH"

build/cj2fcj: frontend/main.cpp frontend/macros.cpp frontend/lowering.cpp frontend/spec_parser.cpp frontend/spec.cpp \
             frontend/model_parser.cpp frontend/model_binding.cpp frontend/model_binding.h \
             frontend/formal_cangjie.h frontend/spec.h $(SDK_LIB)/libcangjie-lsp.so
	mkdir -p build
	$(CXX) $(CXXFLAGS) -std=c++17 -DCANGJIE_CODEGEN_CJNATIVE_BACKEND -isystem "$(CANGJIE_HOME)/include" \
		$(filter %.cpp,$^) -L"$(SDK_LIB)" -Wl,-rpath,"$(SDK_LIB)" -lcangjie-lsp -pthread -ldl -o $@

# The pinned ViperServer assembly contains Silver, spray-json and scalac.
build/classes/fcj/Main.class: $(wildcard backend/*.scala) $(VIPER_JAR)
	@test -f "$(VIPER_JAR)" || { echo 'Set VIPER_JAR or enter nix develop' >&2; exit 1; }
	mkdir -p build/classes
	$(JAVA) -cp "$(VIPER_JAR)" scala.tools.nsc.Main -classpath "$(VIPER_JAR)" -d build/classes backend/*.scala
