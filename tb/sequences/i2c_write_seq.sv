//-----------------------------------------------------------------------------
// File: i2c_write_seq.sv
// Purpose: I2C write transaction sequence
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------

class i2c_write_seq extends i2c_base_seq;

    rand bit [6:0] slave_addr;
    rand bit [7:0] data[];
    
    constraint valid_data {
        data.size() inside {[1:8]};
    }

    `uvm_object_utils(i2c_write_seq)

    function new(string name = "i2c_write_seq");
        super.new(name);
    endfunction

    task body();
        i2c_transaction txn;
        
        txn = i2c_transaction::type_id::create("txn");
        start_item(txn);
        
        txn.slave_addr = slave_addr;
        txn.rw = 0;
        txn.data = data;
        txn.generate_start = 1;
        txn.generate_stop = 1;
        
        finish_item(txn);
        
        `uvm_info("SEQ", $sformatf("Write seq: addr=0x%02h, %0d bytes", slave_addr, data.size()), UVM_MEDIUM)
    endtask

endclass