//-----------------------------------------------------------------------------
// File: i2c_random_seq.sv
// Purpose: Random I2C transaction sequence
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------

class i2c_random_seq extends i2c_base_seq;

    rand int num_transactions;
    
    constraint reasonable_count {
        num_transactions inside {[50:200]};
    }

    `uvm_object_utils(i2c_random_seq)

    function new(string name = "i2c_random_seq");
        super.new(name);
    endfunction

    task body();
        i2c_transaction txn;
        
        for (int i = 0; i < num_transactions; i++) begin
            txn = i2c_transaction::type_id::create($sformatf("txn_%0d", i));
            start_item(txn);
            
            if (!txn.randomize()) begin
                `uvm_error("SEQ", "Randomization failed")
            end
            
            finish_item(txn);
            
            `uvm_info("SEQ", $sformatf("Random transaction %0d: %s", i, txn.convert2string()), UVM_HIGH)
        end
    endtask

endclass