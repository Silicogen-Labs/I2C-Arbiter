//-----------------------------------------------------------------------------
// File: i2c_random_test.sv
// Purpose: Random constrained test for I2C controller
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_random_test extends i2c_base_test;

    int num_transactions = 100;
    
    `uvm_component_utils(i2c_random_test)

    function new(string name = "i2c_random_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        i2c_random_seq rand_seq;
        virtual i2c_interface vif;
        
        phase.raise_objection(this, "Random test running");
        
        if (!uvm_config_db#(virtual i2c_interface)::get(null, "uvm_test_top.env.master_agent", "vif", vif))
            `uvm_fatal("TEST", "Failed to get vif")
        vif.rst_n = 1'b1;
        repeat(5) @(posedge vif.clk);
        vif.write_reg(3'h0, 8'h0F);
        vif.write_reg(3'h1, 8'h00);
        vif.write_reg(3'h2, 8'hC0);
        
        `uvm_info("TEST", $sformatf("=== RANDOM TEST: %0d transactions ===", num_transactions), UVM_LOW)
        
        rand_seq = i2c_random_seq::type_id::create("rand_seq");
        rand_seq.num_transactions = num_transactions;
        
        rand_seq.start(env.master_agent.sequencer);
        
        `uvm_info("TEST", "=== RANDOM TEST COMPLETE ===", UVM_LOW)
        
        phase.drop_objection(this, "Random test complete");
    endtask

endclass