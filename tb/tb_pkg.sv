//-----------------------------------------------------------------------------
// File: tb_pkg.sv
// Purpose: UVM package for I2C testbench - compiles all components in order
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------

package tb_pkg;

    import uvm_pkg::*;
    `include "uvm_macros.svh"
    
    `include "i2c_types.sv"
    `include "i2c_transaction.sv"
    
    `include "master_agent/i2c_master_sequencer.sv"
    `include "master_agent/i2c_master_monitor.sv"
    `include "master_agent/i2c_master_driver.sv"
    `include "master_agent/i2c_master_agent.sv"
    
    `include "i2c_scoreboard.sv"
    `include "i2c_coverage.sv"
    `include "i2c_env.sv"
    
    `include "sequences/i2c_base_seq.sv"
    `include "sequences/i2c_write_seq.sv"
    `include "sequences/i2c_read_seq.sv"
    `include "sequences/i2c_random_seq.sv"
    `include "sequences/i2c_arb_seq.sv"
    `include "sequences/i2c_stretch_seq.sv"
    
    `include "tests/i2c_base_test.sv"
    `include "tests/i2c_smoke_test.sv"
    `include "tests/i2c_directed_test.sv"
    `include "tests/i2c_random_test.sv"
    `include "tests/i2c_arb_test.sv"
    `include "tests/i2c_stretch_test.sv"

endpackage