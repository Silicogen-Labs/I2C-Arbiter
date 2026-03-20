//-----------------------------------------------------------------------------
// Module: i2c_bit_ctrl
// Purpose: Bit-level I2C bus controller with FSM for START/STOP/RD/WR
// Author: SilicogenAI
// Date: 2026-03-15
// Description:
//   Implements bit-level I2C operations:
//   - START condition generation (5 states: START_A through START_E)
//   - STOP condition generation (4 states: STOP_A through STOP_D)
//   - Bit write with arbitration check (4 states: WR_A through WR_D)
//   - Bit read with ACK/NACK handling (4 states: RD_A through RD_D)
//   - Clock stretch detection and handling
//
//   State encoding: 5-bit for 18 states
//   Based on OpenCores i2c master by Richard Herveille.
//-----------------------------------------------------------------------------

module i2c_bit_ctrl (
    input  wire clk,
    input  wire rst_n,
    input  wire en,
    input  wire cnt0,
    input  wire cnt1,
    input  wire cnt2,
    input  wire cnt3,
    input  wire cmd_start,
    input  wire cmd_stop,
    input  wire cmd_read,
    input  wire cmd_write,
    input  wire din,
    input  wire ack_in,
    input  wire scl_sync,
    input  wire sda_sync,
    output wire scl_oen,
    output wire sda_oen,
    output wire done,
    output wire arb_lost,
    output wire dout
);

    localparam [4:0]
        IDLE    = 5'b00000,
        START_A = 5'b00001,
        START_B = 5'b00010,
        START_C = 5'b00011,
        START_D = 5'b00100,
        START_E = 5'b00101,
        STOP_A  = 5'b00110,
        STOP_B  = 5'b00111,
        STOP_C  = 5'b01000,
        STOP_D  = 5'b01001,
        RD_A    = 5'b01010,
        RD_B    = 5'b01011,
        RD_C    = 5'b01100,
        RD_D    = 5'b01101,
        WR_A    = 5'b01110,
        WR_B    = 5'b01111,
        WR_C    = 5'b10000,
        WR_D    = 5'b10001;

    reg [4:0] state;
    reg [4:0] next_state;
    reg       dout_reg;
    reg       scl_hold;  // Keep SCL LOW between START and STOP

    wire slave_wait;
    wire sda_chk;

    assign slave_wait = scl_oen && !scl_sync;
    assign sda_chk = (state == WR_C) && cnt2;
    assign arb_lost = sda_chk && sda_oen && !sda_sync;

    // Track whether we're in an active transfer (between START and STOP).
    // While active, IDLE must keep SCL LOW to prevent spurious clock edges.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            scl_hold <= 1'b0;
        else if (!en || arb_lost)
            scl_hold <= 1'b0;
        else if (state == START_E)
            scl_hold <= 1'b1;
        else if (state == STOP_D)
            scl_hold <= 1'b0;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end else if (arb_lost) begin
            state <= IDLE;
        end else if (!en) begin
            state <= IDLE;
        end else if (slave_wait) begin
            state <= state;
        end else begin
            state <= next_state;
        end
    end

    always @(*) begin
        next_state = state;
        case (state)
            IDLE: begin
                if (cmd_start)    next_state = START_A;
                else if (cmd_stop)  next_state = STOP_A;
                else if (cmd_read)  next_state = RD_A;
                else if (cmd_write) next_state = WR_A;
            end
            START_A: if (cnt1) next_state = START_B;
            START_B: if (cnt2) next_state = START_C;
            START_C: if (cnt3) next_state = START_D;
            START_D: if (cnt0) next_state = START_E;
            START_E:           next_state = IDLE;
            STOP_A:  if (cnt1) next_state = STOP_B;
            STOP_B:  if (cnt2) next_state = STOP_C;
            STOP_C:  if (cnt3) next_state = STOP_D;
            STOP_D:            next_state = IDLE;
            RD_A:    if (cnt1) next_state = RD_B;
            RD_B:    if (cnt2) next_state = RD_C;
            RD_C:    if (cnt3) next_state = RD_D;
            RD_D:             next_state = IDLE;
            WR_A:    if (cnt1) next_state = WR_B;
            WR_B:    if (cnt2) next_state = WR_C;
            WR_C:    if (cnt3) next_state = WR_D;
            WR_D:             next_state = IDLE;
            default:           next_state = IDLE;
        endcase
    end

    reg scl_oen_reg;
    reg sda_oen_reg;

    always @(*) begin
        scl_oen_reg = 1'b1;
        case (state)
            IDLE: begin
                // Keep SCL LOW during an active transfer (between START and STOP)
                // or when commands are pending. Release SCL only when truly idle.
                if (scl_hold || cmd_stop || cmd_read || cmd_write)
                    scl_oen_reg = 1'b0;
                else
                    scl_oen_reg = 1'b1;
            end
            START_C, START_D, START_E, STOP_A,
            WR_A, WR_D, RD_A, RD_D:
                scl_oen_reg = 1'b0;
            default:
                scl_oen_reg = 1'b1;
        endcase
    end

    always @(*) begin
        sda_oen_reg = 1'b1;
        case (state)
            START_B, START_C, START_D:
                sda_oen_reg = 1'b0;
            STOP_A, STOP_B:
                sda_oen_reg = 1'b0;
            WR_A, WR_B, WR_C:
                sda_oen_reg = din;
            RD_D:
                sda_oen_reg = ack_in;
            default:
                sda_oen_reg = 1'b1;
        endcase
    end

    assign scl_oen = scl_oen_reg;
    assign sda_oen = sda_oen_reg;

    assign done = (state == START_E) || (state == STOP_D) ||
                  (state == RD_D) || (state == WR_D);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dout_reg <= 1'b0;
        end else if (state == RD_B && cnt2) begin
            dout_reg <= sda_sync;
        end
    end

    assign dout = dout_reg;

endmodule