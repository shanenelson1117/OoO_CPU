# Wrapper around riscv-tests' isa/Makefile that builds only the
# physical-memory (-p-) variants of the requested suites. The -v- variants
# compile C sources that need a libc, which bare-metal toolchains may lack.
#
# Usage (from an empty build directory):
#   make -f riscv-tests.mk src_dir=<riscv-tests>/isa XLEN=32 SUITES="rv32ui rv32um" p-tests

include $(src_dir)/Makefile

.PHONY: p-tests
p-tests: $(foreach s,$(SUITES),$($(s)_p_tests))
