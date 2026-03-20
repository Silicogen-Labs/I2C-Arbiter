//-----------------------------------------------------------------------------
// Module: i2c_clock_gen
// Purpose: SCL clock generation with prescaler and clock stretch support
// Author: SilicogenAI
// Date: 2026-03-15
// Description:
//   Generates 4-phase clock enables (cnt0-cnt3) from system clock.
//   Prescaler determines SCL frequency: fSCL = fSYS / (5 * (prescale + 1))
//   Stalls when slave_wait is asserted (clock stretching).
//
//   4-Phase Clock Enable Scheme:
//   - cnt0: SCL LOW midpoint - drive/sample SDA
//   - cnt1: SCL LOW->HIGH transition
//   - cnt2: SCL HIGH midpoint - check arbitration, sample data
//   - cnt3: SCL HIGH->LOW transition
//
//   Based on OpenCores i2c master by Richard Herveille.
//-----------------------------------------------------------------------------

module i2c_clock_gen (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [15:0] prescale,
    input  wire        en,
    input  wire        slave_wait,
    output wire        cnt0,
    output wire        cnt1,
    output wire        cnt2,
    output wire        cnt3,
    output wire        clk_en
);

    reg [15:0] counter;
    reg [1:0]  phase;
    wire       tick;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            counter <= 16'h0000;
        end else if (!en) begin
            counter <= 16'h0000;
        end else if (slave_wait) begin
            counter <= counter;
        end else begin
            if (counter == prescale)
                counter <= 16'h0000;
            else
                counter <= counter + 16'h0001;
        end
    end

    assign tick = en && !slave_wait && (counter == prescale);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            phase <= 2'b00;
        end else if (!en) begin
            phase <= 2'b00;
        end else if (tick) begin
            phase <= phase + 2'b01;
        end
    end

    assign cnt0   = tick && (phase == 2'b00);
    assign cnt1   = tick && (phase == 2'b01);
    assign cnt2   = tick && (phase == 2'b10);
    assign cnt3   = tick && (phase == 2'b11);
    assign clk_en = tick;

endmodule