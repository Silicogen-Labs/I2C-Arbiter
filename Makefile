# I2C Controller Makefile
# QuestaSim + Yosys automation

#==============================================================================
# Tool Configuration
#==============================================================================
VLIB  = vlib
VLOG  = vlog
VSIM  = vsim

WORK  = work

# UVM include - use QUESTA_HOME to avoid version mismatch
UVM_INC = +incdir+$(QUESTA_HOME)/verilog_src/uvm-1.2/src

# Source include paths
SRC_INC = +incdir+tb +incdir+tb/uvm_env +incdir+tb/uvm_env/master_agent \
          +incdir+tb/uvm_env/slave_agent +incdir+tb/sequences \
          +incdir+tb/tests +incdir+tb/assertions

# RTL sources
RTL_SRC = rtl/i2c_bus_sync.v rtl/i2c_clock_gen.v rtl/i2c_bit_ctrl.v \
          rtl/i2c_byte_ctrl.v rtl/i2c_register_file.v rtl/i2c_controller_top.v \
          tb/i2c_slave_model.v tb/i2c_master_bfm.v

# UVM testbench sources (order matters)
TB_SRC  = tb/uvm_env/i2c_interface.sv tb/assertions/i2c_protocol_checker.sv \
          tb/tb_pkg.sv tb/tb_top.sv

# Simulation timeout
TIMEOUT = 200 ms

# All UVM test names
TESTS = i2c_smoke_test i2c_directed_test i2c_random_test i2c_arb_test i2c_stretch_test

#==============================================================================
# Default
#==============================================================================
.PHONY: help
help:
	@echo "I2C Controller - UVM Verification"
	@echo ""
	@echo "  make compile          - Clean compile RTL + UVM testbench"
	@echo "  make test TEST=name   - Run a single UVM test"
	@echo "  make smoke            - Run smoke test"
	@echo "  make all-tests        - Run ALL UVM tests sequentially"
	@echo "  make simple           - Run simple (non-UVM) test"
	@echo "  make clean            - Remove work library"
	@echo ""
	@echo "Tests: $(TESTS)"

#==============================================================================
# Compile
#==============================================================================
.PHONY: compile
compile: clean
	@echo "=== COMPILE ==="
	$(VLIB) $(WORK)
	$(VLOG) -work $(WORK) $(RTL_SRC)
	$(VLOG) -sv -work $(WORK) $(UVM_INC) $(SRC_INC) $(TB_SRC)
	@echo "=== COMPILE OK ==="

#==============================================================================
# Run single test
#==============================================================================
.PHONY: test
test:
ifndef TEST
	$(error Usage: make test TEST=i2c_smoke_test)
endif
	@echo "=== RUN $(TEST) ==="
	$(VSIM) -batch -64 +UVM_TESTNAME=$(TEST) \
		-do "run $(TIMEOUT); quit" work.tb_top 2>&1 | tee sim/$(TEST).log
	@echo ""
	@grep -E "(TEST PASSED|TEST FAILED|UVM_ERROR|UVM_FATAL)" sim/$(TEST).log || true
	@echo "=== DONE $(TEST) ==="

#==============================================================================
# Convenience targets
#==============================================================================
.PHONY: smoke
smoke: compile
	@$(MAKE) --no-print-directory test TEST=i2c_smoke_test

.PHONY: simple
simple: clean
	$(VLIB) $(WORK)
	$(VLOG) -sv -work $(WORK) +incdir+rtl tb/simple_test.sv $(RTL_SRC)
	$(VSIM) -batch -do "run 50 us; quit" work.simple_test

#==============================================================================
# Run ALL tests
#==============================================================================
.PHONY: all-tests
all-tests: compile
	@echo "============================================"
	@echo "  RUNNING ALL UVM TESTS"
	@echo "============================================"
	@mkdir -p sim
	@pass=0; fail=0; \
	for t in $(TESTS); do \
		echo ""; \
		echo "--- Running $$t ---"; \
		$(VSIM) -batch -64 +UVM_TESTNAME=$$t \
			-do "run $(TIMEOUT); quit" work.tb_top > sim/$$t.log 2>&1; \
		if grep -q "TEST PASSED" sim/$$t.log; then \
			echo "  $$t: PASSED"; \
			pass=$$((pass+1)); \
		else \
			echo "  $$t: FAILED"; \
			fail=$$((fail+1)); \
		fi; \
		grep "Total:" sim/$$t.log | sed 's/^#  */    /'; \
		grep "DATA_MISMATCH" sim/$$t.log | sed 's/^.*\[DATA_MISMATCH\]/    MISMATCH:/'; \
		grep "DATA INTEGRITY" sim/$$t.log | sed 's/^.*\[SCOREBOARD\]/    INTEGRITY:/'; \
	done; \
	echo ""; \
	echo "============================================"; \
	echo "  RESULTS: $$pass passed, $$fail failed"; \
	echo "============================================"

#==============================================================================
# Clean
#==============================================================================
.PHONY: clean
clean:
	rm -rf $(WORK) transcript vsim.wlf *.ucdb

#==============================================================================
# Synthesis (Yosys)
#==============================================================================
# VLSI tools path (if not in PATH already)
VLSI_TOOLS := /silicogenplayground/Work/vlsi/tools/OpenROAD-flow-scripts/tools/install
export PATH := $(VLSI_TOOLS)/yosys/bin:$(VLSI_TOOLS)/OpenROAD/bin:$(PATH)

.PHONY: synth synth-check

RTL_SYNTH = rtl/i2c_bus_sync.v rtl/i2c_clock_gen.v rtl/i2c_bit_ctrl.v \
            rtl/i2c_byte_ctrl.v rtl/i2c_register_file.v rtl/i2c_controller_top.v

synth: synth-check
	@echo "=== Running Yosys Synthesis ==="
	cd syn && yosys -q -l synth.log synth.tcl
	@echo "=== Synthesis Complete ==="
	@echo "Check syn/synth.log for results"
	@grep -E "Number of cells|Estimated gate count|Max frequency|Chip area" syn/synth.log || echo "Synthesis completed (check log for details)"

synth-check:
	@which yosys >/dev/null 2>&1 || (echo "ERROR: Yosys not found in PATH"; exit 1)
	@test -f syn/sky130hd.lib || (echo "WARNING: sky130hd.lib not found, using generic cells"; touch syn/sky130hd.lib)
	@echo "Yosys found: $$(yosys --version 2>&1 | head -1)"
