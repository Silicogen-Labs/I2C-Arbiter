//-----------------------------------------------------------------------------
// File: i2c_protocol_checker.sv
// Purpose: SVA assertions for I2C protocol compliance
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------

module i2c_protocol_checker (
    input bit clk,
    input wire scl,
    input wire sda,
    input wire scl_oen,
    input wire sda_oen
);

    bit [1:0] scl_sync, sda_sync;
    
    always @(posedge clk) begin
        scl_sync <= {scl_sync[0], scl};
        sda_sync <= {sda_sync[0], sda};
    end
    
    wire scl_rise = ~scl_sync[1] & scl_sync[0];
    wire scl_fall = scl_sync[1] & ~scl_sync[0];
    wire sda_rise = ~sda_sync[1] & sda_sync[0];
    wire sda_fall = sda_sync[1] & ~sda_sync[0];
    
    wire start_cond = scl_sync[1] && sda_fall;
    wire stop_cond  = scl_sync[1] && sda_rise;

    property p_start_valid;
        @(posedge clk) start_cond |-> scl_sync[1];
    endproperty

    property p_stop_valid;
        @(posedge clk) stop_cond |-> scl_sync[1];
    endproperty

    assert property (p_start_valid)
        else $error("START condition not during SCL HIGH");
    
    assert property (p_stop_valid)
        else $error("STOP condition not during SCL HIGH");

    cover property (p_start_valid);
    cover property (p_stop_valid);

endmodule