//-----------------------------------------------------------------------------
// File: i2c_slave_agent.sv
// Purpose: UVM agent for I2C slave BFM
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_slave_agent extends uvm_agent;

    i2c_slave_driver  driver;
    i2c_slave_monitor monitor;
    
    uvm_analysis_port #(i2c_transaction) ap;
    
    `uvm_component_utils(i2c_slave_agent)

    function new(string name = "i2c_slave_agent", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        
        monitor = i2c_slave_monitor::type_id::create("monitor", this);
        
        if (get_is_active() == UVM_ACTIVE) begin
            driver = i2c_slave_driver::type_id::create("driver", this);
        end
        
        ap = new("ap", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        monitor.ap.connect(ap);
    endfunction

endclass