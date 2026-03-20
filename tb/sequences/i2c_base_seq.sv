//-----------------------------------------------------------------------------
// File: i2c_base_seq.sv
// Purpose: Base sequence for I2C transactions
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_base_seq extends uvm_sequence #(i2c_transaction);

    `uvm_object_utils(i2c_base_seq)

    function new(string name = "i2c_base_seq");
        super.new(name);
    endfunction

    task pre_body();
        `uvm_info("SEQ", "Starting sequence", UVM_HIGH)
    endtask

    task post_body();
        `uvm_info("SEQ", "Sequence complete", UVM_HIGH)
    endtask

endclass