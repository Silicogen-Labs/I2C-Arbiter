//-----------------------------------------------------------------------------
// File: i2c_stretch_test.sv
// Purpose: Clock stretching test for I2C controller
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_stretch_test extends i2c_base_test;

    `uvm_component_utils(i2c_stretch_test)

    function new(string name = "i2c_stretch_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        i2c_write_seq write_seq;
        i2c_read_seq read_seq;
        int stretch_durations[] = '{100, 500, 1000};
        virtual i2c_interface vif;
        
        phase.raise_objection(this, "Clock stretch test running");
        
        if (!uvm_config_db#(virtual i2c_interface)::get(null, "uvm_test_top.env.master_agent", "vif", vif))
            `uvm_fatal("TEST", "Failed to get vif")
        vif.rst_n = 1'b1;
        repeat(5) @(posedge vif.clk);
        vif.write_reg(3'h0, 8'h0F);
        vif.write_reg(3'h1, 8'h00);
        vif.write_reg(3'h2, 8'hC0);
        
        `uvm_info("TEST", "=== CLOCK STRETCH TEST ===", UVM_LOW)
        
        foreach (stretch_durations[i]) begin
            `uvm_info("TEST", $sformatf("Testing %0d cycle stretch", stretch_durations[i]), UVM_LOW)
            
            vif.slave_stretch_enable = 1'b1;
            vif.slave_stretch_cycles = stretch_durations[i];
            
            write_seq = i2c_write_seq::type_id::create($sformatf("stretch_write_%0d", i));
            write_seq.slave_addr = 7'h50;
            write_seq.data = '{8'hAA, 8'h55};
            write_seq.start(env.master_agent.sequencer);
            
            #500000;
            
            read_seq = i2c_read_seq::type_id::create($sformatf("stretch_read_%0d", i));
            read_seq.slave_addr = 7'h50;
            read_seq.num_bytes = 2;
            read_seq.start(env.master_agent.sequencer);
            
            #500000;
        end
        
        vif.slave_stretch_enable = 1'b0;
        
        `uvm_info("TEST", "=== CLOCK STRETCH TEST COMPLETE ===", UVM_LOW)
        
        phase.drop_objection(this, "Clock stretch test complete");
    endtask

endclass