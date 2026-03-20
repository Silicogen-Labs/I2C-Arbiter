//-----------------------------------------------------------------------------
// File: i2c_env.sv
// Purpose: UVM environment for I2C verification
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_env extends uvm_env;

    i2c_master_agent  master_agent;
    i2c_scoreboard    scoreboard;
    i2c_coverage      coverage;
    
    `uvm_component_utils(i2c_env)

    function new(string name = "i2c_env", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        
        master_agent = i2c_master_agent::type_id::create("master_agent", this);
        scoreboard   = i2c_scoreboard::type_id::create("scoreboard", this);
        coverage     = i2c_coverage::type_id::create("coverage", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        
        master_agent.ap.connect(scoreboard.master_ap);
        master_agent.ap.connect(coverage.analysis_export);
    endfunction

endclass