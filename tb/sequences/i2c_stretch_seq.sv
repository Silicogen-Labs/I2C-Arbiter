//-----------------------------------------------------------------------------
// File: i2c_stretch_seq.sv
// Purpose: I2C clock stretching test sequence
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_stretch_seq extends i2c_base_seq;

    rand bit [6:0] slave_addr;
    rand int stretch_duration;
    
    constraint valid_stretch {
        stretch_duration inside {50, 200, 500, 1000};
    }

    `uvm_object_utils(i2c_stretch_seq)

    function new(string name = "i2c_stretch_seq");
        super.new(name);
    endfunction

    task body();
        i2c_transaction txn;
        
        txn = i2c_transaction::type_id::create("txn");
        start_item(txn);
        
        txn.slave_addr = slave_addr;
        txn.rw = 0;
        txn.data = new[2];
        txn.data[0] = 8'hAA;
        txn.data[1] = 8'h55;
        txn.generate_start = 1;
        txn.generate_stop = 1;
        txn.stretch_enable = 1;
        txn.stretch_cycles = stretch_duration;
        
        finish_item(txn);
        
        `uvm_info("STRETCH_SEQ", $sformatf("Transaction with %0d cycle stretch", stretch_duration), UVM_MEDIUM)
    endtask

endclass