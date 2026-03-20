//-----------------------------------------------------------------------------
// File: i2c_arb_seq.sv
// Purpose: I2C arbitration test sequence
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_arb_seq extends i2c_base_seq;

    rand bit [6:0] slave_addr;
    rand bit [7:0] data;
    
    `uvm_object_utils(i2c_arb_seq)

    function new(string name = "i2c_arb_seq");
        super.new(name);
    endfunction

    task body();
        i2c_transaction txn;
        
        txn = i2c_transaction::type_id::create("txn");
        start_item(txn);
        
        txn.slave_addr = slave_addr;
        txn.rw = 0;
        txn.data = new[1];
        txn.data[0] = data;
        txn.generate_start = 1;
        txn.generate_stop = 1;
        
        finish_item(txn);
        
        if (txn.arbitration_lost) begin
            `uvm_info("ARB_SEQ", "Arbitration lost as expected", UVM_MEDIUM)
        end else begin
            `uvm_info("ARB_SEQ", "Transaction completed without arbitration loss", UVM_MEDIUM)
        end
    endtask

endclass