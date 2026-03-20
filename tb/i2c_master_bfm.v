//-----------------------------------------------------------------------------
// Module: i2c_master_bfm
// Purpose: Second I2C master BFM for arbitration testing
// Author: SilicogenAI
// Date: 2026-03-15
// Description:
//   Simple master that can generate START, send address, and drive SDA
//   to cause arbitration loss. Used for testing arb_lost functionality.
//-----------------------------------------------------------------------------

module i2c_master_bfm (
    input  wire        clk,
    input  wire        rst_n,
    inout  wire        scl,
    inout  wire        sda,
    input  wire        go,
    input  wire [6:0]  slave_addr,
    input  wire        rw,
    output reg         done,
    output reg         arb_lost_det,
    input  wire [7:0]  tx_data,
    output reg  [7:0]  rx_data,
    input  wire        compete_enable
);

    reg sda_out;
    reg scl_out;
    reg [7:0] shift_reg;
    reg [3:0] bit_cnt;
    reg [3:0] state;
    
    reg scl_q, sda_q;
    reg [15:0] delay_cnt;
    
    localparam IDLE       = 4'd0;
    localparam START      = 4'd1;
    localparam ADDR       = 4'd2;
    localparam COMPETE    = 4'd3;
    localparam DRIVE_LOW  = 4'd4;
    localparam WAIT_ARB   = 4'd5;
    localparam DONE_STATE = 4'd6;
    
    wire scl_rise = ~scl_q && scl;
    wire scl_fall = scl_q && ~scl;
    wire sda_fall = sda_q && ~sda;
    wire sda_rise = ~sda_q && sda;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_q <= 1'b1;
            sda_q <= 1'b1;
        end else begin
            scl_q <= scl;
            sda_q <= sda;
        end
    end
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            sda_out <= 1'b1;
            scl_out <= 1'b1;
            shift_reg <= 8'h00;
            bit_cnt <= 4'd0;
            done <= 1'b0;
            arb_lost_det <= 1'b0;
            delay_cnt <= 16'd0;
        end else begin
            done <= 1'b0;
            
            case (state)
                IDLE: begin
                    sda_out <= 1'b1;
                    scl_out <= 1'b1;
                    if (go && compete_enable) begin
                        state <= START;
                        delay_cnt <= 16'd0;
                    end
                end
                
                START: begin
                    if (delay_cnt < 16'd100) begin
                        delay_cnt <= delay_cnt + 1;
                        if (delay_cnt < 16'd50)
                            sda_out <= 1'b0;
                        else
                            scl_out <= 1'b0;
                    end else begin
                        state <= ADDR;
                        shift_reg <= {slave_addr, rw};
                        bit_cnt <= 4'd0;
                        delay_cnt <= 16'd0;
                    end
                end
                
                ADDR: begin
                    if (delay_cnt < 16'd100) begin
                        delay_cnt <= delay_cnt + 1;
                        if (delay_cnt == 16'd25) begin
                            sda_out <= shift_reg[7];
                        end else if (delay_cnt == 16'd50) begin
                            scl_out <= 1'b1;
                        end else if (delay_cnt == 16'd75) begin
                            scl_out <= 1'b0;
                            shift_reg <= {shift_reg[6:0], 1'b0};
                            if (bit_cnt == 7) begin
                                state <= COMPETE;
                            end else begin
                                bit_cnt <= bit_cnt + 1;
                                delay_cnt <= 16'd0;
                            end
                        end
                    end
                end
                
                COMPETE: begin
                    state <= DRIVE_LOW;
                    sda_out <= 1'b0;
                end
                
                DRIVE_LOW: begin
                    sda_out <= 1'b0;
                    delay_cnt <= delay_cnt + 1;
                    if (delay_cnt > 16'd200) begin
                        state <= WAIT_ARB;
                        delay_cnt <= 16'd0;
                    end
                end
                
                WAIT_ARB: begin
                    if (scl && !sda) begin
                        arb_lost_det <= 1'b1;
                        state <= DONE_STATE;
                    end else if (delay_cnt > 16'd1000) begin
                        state <= DONE_STATE;
                    end else begin
                        delay_cnt <= delay_cnt + 1;
                    end
                end
                
                DONE_STATE: begin
                    sda_out <= 1'b1;
                    scl_out <= 1'b1;
                    done <= 1'b1;
                    state <= IDLE;
                end
                
                default: state <= IDLE;
            endcase
        end
    end
    
    assign sda = sda_out ? 1'bz : 1'b0;
    assign scl = scl_out ? 1'bz : 1'b0;

endmodule