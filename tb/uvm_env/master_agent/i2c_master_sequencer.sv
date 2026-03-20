//-----------------------------------------------------------------------------
// File: i2c_master_sequencer.sv
// Purpose: UVM sequencer for I2C master
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_master_sequencer extends uvm_sequencer #(i2c_transaction);

    `uvm_component_utils(i2c_master_sequencer)

    function new(string name = "i2c_master_sequencer", uvm_component parent = null);
        super.new(name, parent);
    endfunction

endclass