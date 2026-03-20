//-----------------------------------------------------------------------------
// File: i2c_directed_test.sv
// Purpose: Directed tests for specific I2C scenarios
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_directed_test extends i2c_base_test;

    `uvm_component_utils(i2c_directed_test)

    function new(string name = "i2c_directed_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        i2c_write_seq write_seq;
        i2c_read_seq read_seq;
        virtual i2c_interface vif;
        
        phase.raise_objection(this, "Directed test running");
        
        if (!uvm_config_db#(virtual i2c_interface)::get(null, "uvm_test_top.env.master_agent", "vif", vif)) begin
            `uvm_fatal("TEST", "Failed to get vif from config_db")
        end
        vif.rst_n = 1'b1;
        repeat(5) @(posedge vif.clk);
        vif.write_reg(3'h0, 8'h0F);
        vif.write_reg(3'h1, 8'h00);
        vif.write_reg(3'h2, 8'hC0);
        
        `uvm_info("TEST", "=== TEST 1: Write then read back (data integrity) ===", UVM_LOW)
        write_seq = i2c_write_seq::type_id::create("write_seq");
        write_seq.slave_addr = 7'h50;
        write_seq.data = '{8'hDE, 8'hAD, 8'hBE, 8'hEF};
        write_seq.start(env.master_agent.sequencer);
        
        read_seq = i2c_read_seq::type_id::create("read_seq");
        read_seq.slave_addr = 7'h50;
        read_seq.num_bytes = 4;
        read_seq.start(env.master_agent.sequencer);
        #50000;
        
        `uvm_info("TEST", "=== TEST 2: Multi-byte write ===", UVM_LOW)
        write_seq = i2c_write_seq::type_id::create("write_seq2");
        write_seq.slave_addr = 7'h50;
        write_seq.data = '{8'h11, 8'h22, 8'h33, 8'h44};
        write_seq.start(env.master_agent.sequencer);
        #50000;
        
        `uvm_info("TEST", "=== TEST 3: Multi-byte read ===", UVM_LOW)
        read_seq = i2c_read_seq::type_id::create("read_seq2");
        read_seq.slave_addr = 7'h50;
        read_seq.num_bytes = 4;
        read_seq.start(env.master_agent.sequencer);
        #50000;
        
        `uvm_info("TEST", "=== TEST 4: Different slave addresses ===", UVM_LOW)
        for (int i = 0; i < 4; i++) begin
            write_seq = i2c_write_seq::type_id::create($sformatf("write_seq_addr%0d", i));
            write_seq.slave_addr = 7'h50 + i;
            write_seq.data = '{8'hA0 + i};
            write_seq.start(env.master_agent.sequencer);
            #50000;
        end
        
        `uvm_info("TEST", "=== TEST 5: Various data sizes ===", UVM_LOW)
        for (int size = 1; size <= 8; size *= 2) begin
            write_seq = i2c_write_seq::type_id::create($sformatf("write_seq_size%0d", size));
            write_seq.slave_addr = 7'h50;
            write_seq.data = new[size];
            foreach (write_seq.data[j])
                write_seq.data[j] = $random;
            write_seq.start(env.master_agent.sequencer);
            #50000;
        end
        
        `uvm_info("TEST", "=== DIRECTED TEST COMPLETE ===", UVM_LOW)
        
        phase.drop_objection(this, "Directed test complete");
    endtask

endclass