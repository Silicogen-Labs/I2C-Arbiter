//-----------------------------------------------------------------------------
// File: i2c_base_test.sv
// Purpose: Base test for I2C UVM verification
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_base_test extends uvm_test;

    i2c_env env;
    
    `uvm_component_utils(i2c_base_test)

    function new(string name = "i2c_base_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env = i2c_env::type_id::create("env", this);
    endfunction

    task run_phase(uvm_phase phase);
        phase.raise_objection(this, "Test running");
        
        `uvm_info("TEST", "Base test starting", UVM_LOW)
        
        #1000;
        
        phase.drop_objection(this, "Test complete");
    endtask

    function void report_phase(uvm_phase phase);
        uvm_report_server svr;
        svr = uvm_report_server::get_server();
        
        if (svr.get_severity_count(UVM_ERROR) > 0) begin
            `uvm_info("TEST", "TEST FAILED", UVM_NONE)
        end else begin
            `uvm_info("TEST", "TEST PASSED", UVM_NONE)
        end
    endfunction

endclass