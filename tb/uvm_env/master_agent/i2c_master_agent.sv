//-----------------------------------------------------------------------------
// File: i2c_master_agent.sv
// Purpose: UVM agent for I2C master host interface
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_master_agent extends uvm_agent;

    i2c_master_driver     driver;
    i2c_master_monitor    monitor;
    i2c_master_sequencer  sequencer;
    
    uvm_analysis_port #(i2c_transaction) ap;

    `uvm_component_utils(i2c_master_agent)

    function new(string name = "i2c_master_agent", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        
        monitor = i2c_master_monitor::type_id::create("monitor", this);
        
        if (get_is_active() == UVM_ACTIVE) begin
            driver = i2c_master_driver::type_id::create("driver", this);
            sequencer = i2c_master_sequencer::type_id::create("sequencer", this);
        end
        
        ap = new("ap", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        
        if (get_is_active() == UVM_ACTIVE) begin
            driver.seq_item_port.connect(sequencer.seq_item_export);
            driver.ap.connect(ap);
        end
    endfunction

endclass