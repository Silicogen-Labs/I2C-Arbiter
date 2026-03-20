//-----------------------------------------------------------------------------
// File: i2c_slave_monitor.sv
// Purpose: UVM monitor for I2C slave
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_slave_monitor extends uvm_monitor;

    virtual i2c_slave_interface vif;
    uvm_analysis_port #(i2c_transaction) ap;
    
    `uvm_component_utils(i2c_slave_monitor)

    function new(string name = "i2c_slave_monitor", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        ap = new("ap", this);
        if (!uvm_config_db#(virtual i2c_slave_interface)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "Virtual interface not set for slave monitor")
    endfunction

    task run_phase(uvm_phase phase);
        forever begin
            @(vif.cb);
        end
    endtask

endclass