//-----------------------------------------------------------------------------
// File: i2c_master_monitor.sv
// Purpose: UVM monitor for I2C master status
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_master_monitor extends uvm_monitor;

    virtual i2c_interface vif;
    uvm_analysis_port #(i2c_transaction) ap;
    
    `uvm_component_utils(i2c_master_monitor)

    function new(string name = "i2c_master_monitor", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        ap = new("ap", this);
        if (!uvm_config_db#(virtual i2c_interface)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "Virtual interface not set for monitor")
    endfunction

    task run_phase(uvm_phase phase);
        i2c_transaction txn;
        logic [7:0] prev_sr;
        
        forever begin
            @(vif.cb);
            
            if (vif.cb.irq) begin
                logic [7:0] sr;
                vif.read_reg(3'h4, sr);
                
                txn = i2c_transaction::type_id::create("mon_txn");
                txn.arbitration_lost = sr[5];
                
                ap.write(txn);
            end
        end
    endtask

endclass