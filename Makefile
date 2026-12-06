# ========================
# Configuration
# ========================
TOP          := core
RTL_DIR      := source
SIM_DIR      := test
BUILD_DIR    := obj_dir
TESTS_DIR    := build/riscv-tests

VERILATOR    := verilator
RISCV_PREFIX ?= riscv64-unknown-elf-
JOBS         ?= $(shell getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)

RTL_SRCS     := $(wildcard $(RTL_DIR)/*.sv)
TB_SRC       := $(SIM_DIR)/testbench.cc

# The baseline core does not lint cleanly; these warnings are suppressed for
# the build. `make lint` shows everything. UNOPTFLAT is a known false loop:
# fetch's pipe_in struct feeds new_pc, whose output feeds a different field of
# the same struct (older Verilator versions report it).
NOWARN := -Wno-DECLFILENAME -Wno-TIMESCALEMOD -Wno-UNUSEDSIGNAL -Wno-UNDRIVEN \
          -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-VARHIDDEN -Wno-UNOPTFLAT

VFLAGS := --cc --exe --build -j $(JOBS) -O3 -Wall $(NOWARN) \
          -I$(RTL_DIR) --top-module $(TOP) -Mdir $(BUILD_DIR)

RISCV_TESTS_SRC := $(abspath $(SIM_DIR)/riscv-tests)

# v2 core (rtl/). Packages must be compiled in dependency order, so they're listed
# explicitly; every other .sv under rtl/ follows. Once rtl/ has a top module, add
# --top-module to V2_LINT_FLAGS.
V2_DIR        := rtl
V2_PKGS       := $(addprefix $(V2_DIR)/pkg/,core_cfg_pkg.sv isa_pkg.sv uarch_pkg.sv mem_pkg.sv decode_pkg.sv)
V2_SRCS       := $(V2_PKGS) $(filter-out $(V2_PKGS),$(shell find $(V2_DIR) -name '*.sv' 2>/dev/null | sort))
V2_LINT_FLAGS := --lint-only -Wall

# ========================
# Targets
# ========================
.PHONY: all build lint lint-v2 riscv-tests test update-baseline run clean

all: build

## Build the Verilator simulator: obj_dir/Vcore
build: $(BUILD_DIR)/V$(TOP)

$(BUILD_DIR)/V$(TOP): $(RTL_SRCS) $(TB_SRC)
	$(VERILATOR) $(VFLAGS) $(RTL_SRCS) $(TB_SRC)

## Lint with every warning enabled (informational; the baseline is not clean)
lint:
	$(VERILATOR) --lint-only -Wall -I$(RTL_DIR) --top-module $(TOP) $(RTL_SRCS) || true

## Lint the v2 RTL with every warning enabled; fails on any warning (CI runs this)
lint-v2:
	$(VERILATOR) $(V2_LINT_FLAGS) $(V2_SRCS)

## Build the -p- variants of the rv32ui and rv32um tests out of tree, into build/riscv-tests
TEST_SUITES ?= rv32ui rv32um
riscv-tests: $(TESTS_DIR)/.built

$(TESTS_DIR)/.built:
	@test -f $(RISCV_TESTS_SRC)/env/p/riscv_test.h || \
		git submodule update --init --recursive $(SIM_DIR)/riscv-tests
	mkdir -p $(TESTS_DIR)
	$(MAKE) -C $(TESTS_DIR) -f $(abspath $(SIM_DIR)/riscv-tests.mk) \
		src_dir=$(RISCV_TESTS_SRC)/isa XLEN=32 RISCV_PREFIX=$(RISCV_PREFIX) \
		SUITES="$(TEST_SUITES)" -j $(JOBS) p-tests
	touch $@

## Run the regression and compare against test/baseline.txt
test: build riscv-tests
	python3 $(SIM_DIR)/run_tests.py --sim $(BUILD_DIR)/V$(TOP) --tests $(TESTS_DIR) \
		--baseline $(SIM_DIR)/baseline.txt --jobs $(JOBS)

## Re-record test/baseline.txt from the current results
update-baseline: build riscv-tests
	python3 $(SIM_DIR)/run_tests.py --sim $(BUILD_DIR)/V$(TOP) --tests $(TESTS_DIR) \
		--baseline $(SIM_DIR)/baseline.txt --jobs $(JOBS) --update-baseline

## Run one ELF with a commit trace: make run ELF=path/to/elf [TRACE=trace.txt]
TRACE ?= trace.txt
run: build
	@test -n "$(ELF)" || (echo "usage: make run ELF=path/to/elf [TRACE=file]" && exit 1)
	./$(BUILD_DIR)/V$(TOP) $(ELF) --trace $(TRACE) --verbose

clean:
	rm -rf $(BUILD_DIR) build trace.txt
