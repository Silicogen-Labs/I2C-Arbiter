//-----------------------------------------------------------------------------
// Module: i2c_bus_sync
// Purpose: Double-flop synchronizer for I2C bus signals with edge detection
// Author: SilicogenAI
// Date: 2026-03-15
// Description:
//   Synchronizes asynchronous SDA and SCL inputs to the system clock domain.
//   Provides edge detection (rising/falling) for both signals.
//   Reset value is HIGH (bus idle state).
//
//   Based on OpenCores i2c master by Richard Herveille.
//-----------------------------------------------------------------------------

module i2c_bus_sync (
    input  wire clk,
    input  wire rst_n,
    input  wire scl_i,
    input  wire sda_i,
    output wire scl_sync,
    output wire sda_sync,
    output wire scl_rise,
    output wire scl_fall,
    output wire sda_rise,
    output wire sda_fall
);

    reg [1:0] scl_pipe;
    reg [1:0] sda_pipe;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_pipe <= 2'b11;
            sda_pipe <= 2'b11;
        end else begin
            scl_pipe <= {scl_pipe[0], scl_i};
            sda_pipe <= {sda_pipe[0], sda_i};
        end
    end

    assign scl_sync = scl_pipe[1];
    assign sda_sync = sda_pipe[1];

    reg [1:0] scl_delay;
    reg [1:0] sda_delay;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_delay <= 2'b11;
            sda_delay <= 2'b11;
        end else begin
            scl_delay <= {scl_delay[0], scl_pipe[1]};
            sda_delay <= {sda_delay[0], sda_pipe[1]};
        end
    end

    assign scl_rise = ~scl_delay[1] & scl_delay[0];
    assign scl_fall = scl_delay[1] & ~scl_delay[0];
    assign sda_rise = ~sda_delay[1] & sda_delay[0];
    assign sda_fall = sda_delay[1] & ~sda_delay[0];

endmodule