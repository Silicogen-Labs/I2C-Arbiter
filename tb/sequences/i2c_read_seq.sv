//-----------------------------------------------------------------------------
// File: i2c_read_seq.sv
// Purpose: I2C read transaction sequence
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------

class i2c_read_seq extends i2c_base_seq;

    rand bit [6:0] slave_addr;
    rand int num_bytes;
    
    constraint valid_bytes {
        num_bytes inside {[1:8]};
    }

    `uvm_object_utils(i2c_read_seq)

    function new(string name = "i2c_read_seq");
        super.new(name);
    endfunction

    task body();
        i2c_transaction txn;
        
        txn = i2c_transaction::type_id::create("txn");
        start_item(txn);
        
        txn.slave_addr = slave_addr;
        txn.rw = 1;
        txn.data = new[num_bytes];
        foreach (txn.data[i]) txn.data[i] = 0;
        txn.generate_start = 1;
        txn.generate_stop = 1;
        txn.nack_on_last = 1;
        
        finish_item(txn);
        
        `uvm_info("SEQ", $sformatf("Read seq: addr=0x%02h, %0d bytes, received %0d", 
                                   slave_addr, num_bytes, txn.received_data.size()), UVM_MEDIUM)
    endtask

endclass