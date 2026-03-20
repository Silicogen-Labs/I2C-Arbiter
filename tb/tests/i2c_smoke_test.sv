//-----------------------------------------------------------------------------
// File: i2c_smoke_test.sv
// Purpose: Smoke test for basic I2C functionality
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------

class i2c_smoke_test extends i2c_base_test;

    `uvm_component_utils(i2c_smoke_test)

    function new(string name = "i2c_smoke_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        i2c_write_seq write_seq;
        i2c_read_seq read_seq;
        virtual i2c_interface vif;
        
        phase.raise_objection(this, "Smoke test running");
        
        // Get the virtual interface from config_db
        if (!uvm_config_db#(virtual i2c_interface)::get(null, "uvm_test_top.env.master_agent", "vif", vif)) begin
            `uvm_fatal("TEST", "Failed to get vif from config_db")
        end
        
        // Ensure reset is released before any operations
        vif.rst_n = 1'b1;
        repeat(5) @(posedge vif.clk);
        
        // Configure controller FIRST before any transactions
        `uvm_info("TEST", "Configuring controller...", UVM_LOW)
        vif.write_reg(3'h0, 8'h0F);  // PRERlo
        vif.write_reg(3'h1, 8'h00);  // PRERhi
        vif.write_reg(3'h2, 8'hC0);  // CTR: EN=1, IEN=1
        `uvm_info("TEST", "Controller configured: PRER=0x000F, EN=1, IEN=1", UVM_LOW)
        
        #5000;
        
        `uvm_info("TEST", "=== SMOKE TEST: Basic Write ===", UVM_LOW)
        
        write_seq = i2c_write_seq::type_id::create("write_seq");
        write_seq.slave_addr = 7'h50;
        write_seq.data = '{8'hAA, 8'h55};
        
        write_seq.start(env.master_agent.sequencer);
        
        #10000;
        
        `uvm_info("TEST", "=== SMOKE TEST: Basic Read ===", UVM_LOW)
        
        read_seq = i2c_read_seq::type_id::create("read_seq");
        read_seq.slave_addr = 7'h50;
        read_seq.num_bytes = 2;
        
        read_seq.start(env.master_agent.sequencer);
        
        #10000;
        
        `uvm_info("TEST", "=== SMOKE TEST COMPLETE ===", UVM_LOW)
        
        phase.drop_objection(this, "Smoke test complete");
    endtask

endclass