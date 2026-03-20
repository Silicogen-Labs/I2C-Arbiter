//-----------------------------------------------------------------------------
// File: i2c_slave_interface.sv
// Purpose: Interface for I2C slave BFM
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------

interface i2c_slave_interface(input bit clk);

    wire scl;
    wire sda;
    
    bit sda_oe;
    bit scl_oe;
    
    bit start_detected;
    bit stop_detected;
    bit scl_rising;
    bit scl_falling;
    
    bit [1:0] scl_sync;
    bit [1:0] sda_sync;
    
    assign sda = sda_oe ? 1'bz : 1'b0;
    assign scl = scl_oe ? 1'bz : 1'b0;

    always @(posedge clk) begin
        scl_sync <= {scl_sync[0], scl};
        sda_sync <= {sda_sync[0], sda};
    end
    
    always @(posedge clk) begin
        scl_rising <= ~scl_sync[1] & scl_sync[0];
        scl_falling <= scl_sync[1] & ~scl_sync[0];
        start_detected <= (scl_sync[1] == 1) && (sda_sync[1] == 1) && 
                          (sda_sync[0] == 0);
        stop_detected  <= (scl_sync[1] == 1) && (sda_sync[1] == 0) && 
                          (sda_sync[0] == 1);
    end

    clocking cb @(posedge clk);
        default input #1step output #0;
        input scl, sda, scl_rising, scl_falling, start_detected, stop_detected;
        output sda_oe, scl_oe;
    endclocking

endinterface