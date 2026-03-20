# Yosys Synthesis Script for I2C Controller
# Target: Generic cells
# Date: 2026-03-16

# Read RTL source files
yosys read_verilog ../rtl/i2c_bus_sync.v
yosys read_verilog ../rtl/i2c_clock_gen.v
yosys read_verilog ../rtl/i2c_bit_ctrl.v
yosys read_verilog ../rtl/i2c_byte_ctrl.v
yosys read_verilog ../rtl/i2c_register_file.v
yosys read_verilog ../rtl/i2c_controller_top.v

# Set synthesis parameters
yosys hierarchy -check -top i2c_controller_top

# Pre-synthesis optimizations
yosys proc_clean
yosys proc_rmdead
yosys proc_init
yosys proc_arst
yosys proc_mux
yosys proc_dff

# Full synthesis flow
yosys synth

# Optimize
yosys opt -full

# Generate statistics
yosys stat

# Write synthesized netlist
yosys write_verilog -noattr -noexpr i2c_controller_synth.v

# Write JSON for further analysis
yosys write_json i2c_controller_synth.json

# Exit
exit
