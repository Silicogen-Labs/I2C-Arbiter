//-----------------------------------------------------------------------------
// Module: i2c_byte_ctrl
// Purpose: Byte-level I2C controller wrapping bit_ctrl with shift register
// Author: SilicogenAI
// Date: 2026-03-15
// Description:
//   Manages byte-level I2C transfers:
//   - 8-bit shift register for transmit/receive
//   - Bit counter for tracking 8 bits + ACK
//   - 5-state FSM: IDLE, START, READ, WRITE, ACK
//   - Integrates with i2c_bit_ctrl for bit-level operations
//
//   Based on OpenCores i2c master by Richard Herveille.
//-----------------------------------------------------------------------------

module i2c_byte_ctrl (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        en,
    input  wire        cnt0,
    input  wire        cnt1,
    input  wire        cnt2,
    input  wire        cnt3,
    input  wire        cmd_start,
    input  wire        cmd_stop,
    input  wire        cmd_read,
    input  wire        cmd_write,
    input  wire [7:0]  txr,
    input  wire        ack_in,
    input  wire        scl_sync,
    input  wire        sda_sync,
    output wire [7:0]  rxr,
    output wire        scl_oen,
    output wire        sda_oen,
    output wire        done,
    output wire        arb_lost,
    output wire        rxack,
    output wire        busy,
    output wire        tip
);

    localparam [2:0]
        BYTE_IDLE  = 3'b000,
        BYTE_START = 3'b001,
        BYTE_READ  = 3'b010,
        BYTE_WRITE = 3'b011,
        BYTE_ACK   = 3'b100;

    reg [2:0] state;
    reg [2:0] next_state;
    reg [7:0] shift_reg;
    reg [2:0] bit_cnt;
    reg       rxack_reg;

    reg       cmd_start_r;
    reg       cmd_stop_r;
    reg       cmd_read_r;
    reg       cmd_write_r;
    reg       cmd_ack_r;

    // Tracks whether ACK read phase is complete within BYTE_ACK.
    // BYTE_ACK is a 2-phase state when cmd_stop_r is set:
    //   Phase 1: READ (sample slave ACK/NACK) — ack_read_done=0
    //   Phase 2: STOP (generate STOP condition) — ack_read_done=1
    reg       ack_read_done;

    wire bit_ctrl_done;
    wire bit_ctrl_dout;
    wire bit_ctrl_arb_lost;
    wire slave_wait;

    assign slave_wait = scl_oen && !scl_sync;

    // Command capture registers
    //
    // The register file produces 1-cycle pulses for cmd_start/stop/read/write.
    // In IDLE we OR-latch incoming pulses so they're never missed.
    // Outside IDLE, flags are held; cmd_start_r is cleared after the START
    // bit-operation finishes (so it isn't re-issued). All flags clear when
    // the byte operation fully completes (BYTE_ACK final phase + bit_ctrl_done).
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cmd_start_r <= 1'b0;
            cmd_stop_r  <= 1'b0;
            cmd_read_r  <= 1'b0;
            cmd_write_r <= 1'b0;
            cmd_ack_r   <= 1'b0;
        end else if (!en || bit_ctrl_arb_lost) begin
            cmd_start_r <= 1'b0;
            cmd_stop_r  <= 1'b0;
            cmd_read_r  <= 1'b0;
            cmd_write_r <= 1'b0;
            cmd_ack_r   <= 1'b0;
        end else if (state == BYTE_IDLE) begin
            // OR-latch: once set, stays set until FSM consumes it
            cmd_start_r <= cmd_start_r | cmd_start;
            cmd_stop_r  <= cmd_stop_r  | cmd_stop;
            cmd_read_r  <= cmd_read_r  | cmd_read;
            cmd_write_r <= cmd_write_r | cmd_write;
            cmd_ack_r   <= cmd_ack_r   | ack_in;
        end else if (state == BYTE_START && bit_ctrl_done) begin
            // START bit-op done: clear start flag, keep others
            cmd_start_r <= 1'b0;
        end else if (state == BYTE_ACK && bit_ctrl_done) begin
            if (!ack_read_done) begin
                // ACK read just completed; clear data flags but keep cmd_stop_r
                cmd_start_r <= 1'b0;
                cmd_read_r  <= 1'b0;
                cmd_write_r <= 1'b0;
                cmd_ack_r   <= 1'b0;
            end else begin
                // STOP just completed (or no STOP needed); clear everything
                cmd_start_r <= 1'b0;
                cmd_stop_r  <= 1'b0;
                cmd_read_r  <= 1'b0;
                cmd_write_r <= 1'b0;
                cmd_ack_r   <= 1'b0;
            end
        end
        // else: hold current values (implicit)
    end

    // ack_read_done tracking
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            ack_read_done <= 1'b0;
        else if (state != BYTE_ACK)
            ack_read_done <= 1'b0;
        else if (state == BYTE_ACK && bit_ctrl_done && !ack_read_done)
            ack_read_done <= 1'b1;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= BYTE_IDLE;
        end else if (bit_ctrl_arb_lost) begin
            state <= BYTE_IDLE;
        end else if (!en) begin
            state <= BYTE_IDLE;
        end else if (slave_wait) begin
            state <= state;
        end else begin
            state <= next_state;
        end
    end

    always @(*) begin
        next_state = state;
        case (state)
            BYTE_IDLE: begin
                if (cmd_start_r || cmd_stop_r || cmd_read_r || cmd_write_r)
                    next_state = BYTE_START;
            end
            BYTE_START: begin
                if (cmd_start_r) begin
                    if (bit_ctrl_done)
                        next_state = cmd_write_r ? BYTE_WRITE : (cmd_read_r ? BYTE_READ : BYTE_IDLE);
                end else begin
                    next_state = cmd_write_r ? BYTE_WRITE : (cmd_read_r ? BYTE_READ : BYTE_IDLE);
                end
            end
            BYTE_WRITE: begin
                if (bit_ctrl_done) begin
                    if (bit_cnt == 3'b111)
                        next_state = BYTE_ACK;
                    else
                        next_state = BYTE_WRITE;
                end
            end
            BYTE_READ: begin
                if (bit_ctrl_done) begin
                    if (bit_cnt == 3'b111)
                        next_state = BYTE_ACK;
                    else
                        next_state = BYTE_READ;
                end
            end
            BYTE_ACK: begin
                if (bit_ctrl_done) begin
                    if (!ack_read_done) begin
                        // ACK read just completed
                        if (cmd_stop_r)
                            next_state = BYTE_ACK;  // Stay for STOP phase
                        else
                            next_state = BYTE_IDLE;
                    end else begin
                        // STOP completed
                        next_state = BYTE_IDLE;
                    end
                end
            end
            default: next_state = BYTE_IDLE;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            shift_reg <= 8'h00;
            bit_cnt   <= 3'b000;
        end else if (state == BYTE_IDLE && (cmd_read_r || cmd_write_r)) begin
            shift_reg <= txr;
            bit_cnt   <= 3'b000;
        end else if (state == BYTE_WRITE && bit_ctrl_done) begin
            shift_reg <= {shift_reg[6:0], 1'b0};
            bit_cnt   <= bit_cnt + 3'b001;
        end else if (state == BYTE_READ && bit_ctrl_done) begin
            shift_reg <= {shift_reg[6:0], bit_ctrl_dout};
            bit_cnt   <= bit_cnt + 3'b001;
        end else if (state == BYTE_ACK && bit_ctrl_done) begin
            bit_cnt <= 3'b000;
        end
    end

    // Capture slave ACK/NACK when the ACK read completes (first done in BYTE_ACK)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rxack_reg <= 1'b0;
        end else if (state == BYTE_ACK && bit_ctrl_done && !ack_read_done) begin
            rxack_reg <= bit_ctrl_dout;
        end
    end

    wire bit_cmd_start;
    wire bit_cmd_stop;
    wire bit_cmd_read;
    wire bit_cmd_write;
    wire bit_din;
    wire bit_ack_in;

    assign bit_cmd_start = (state == BYTE_START) && !bit_ctrl_done && cmd_start_r;
    // STOP: from BYTE_START (standalone) or BYTE_ACK phase 2 (after ACK)
    assign bit_cmd_stop  = ((state == BYTE_START && !cmd_start_r && !cmd_write_r && !cmd_read_r) ||
                            (state == BYTE_ACK && ack_read_done)) && !bit_ctrl_done && cmd_stop_r;
    // ACK phase 1 (ack_read_done=0):
    //   After BYTE_WRITE: READ slave's ACK/NACK
    //   After BYTE_READ:  WRITE master's ACK/NACK
    assign bit_cmd_read  = (state == BYTE_READ ||
                            (state == BYTE_ACK && !ack_read_done && cmd_write_r)) && !bit_ctrl_done;
    assign bit_cmd_write = (state == BYTE_WRITE ||
                            (state == BYTE_ACK && !ack_read_done && cmd_read_r)) && !bit_ctrl_done;
    // din: data bit for BYTE_WRITE, ACK value for BYTE_ACK after read
    assign bit_din       = (state == BYTE_ACK) ? cmd_ack_r : shift_reg[7];
    assign bit_ack_in    = cmd_ack_r;

    i2c_bit_ctrl bit_ctrl (
        .clk       (clk),
        .rst_n     (rst_n),
        .en        (en),
        .cnt0      (cnt0),
        .cnt1      (cnt1),
        .cnt2      (cnt2),
        .cnt3      (cnt3),
        .cmd_start (bit_cmd_start),
        .cmd_stop  (bit_cmd_stop),
        .cmd_read  (bit_cmd_read),
        .cmd_write (bit_cmd_write),
        .din       (bit_din),
        .ack_in    (bit_ack_in),
        .scl_sync  (scl_sync),
        .sda_sync  (sda_sync),
        .scl_oen   (scl_oen),
        .sda_oen   (sda_oen),
        .done      (bit_ctrl_done),
        .arb_lost  (bit_ctrl_arb_lost),
        .dout      (bit_ctrl_dout)
    );

    assign rxr      = shift_reg;
    // done fires when byte operation fully completes:
    // - After ACK read if no STOP pending
    // - After STOP if STOP was requested
    assign done     = bit_ctrl_done && (state == BYTE_ACK) &&
                      (ack_read_done || !cmd_stop_r);
    assign arb_lost = bit_ctrl_arb_lost;
    assign rxack    = rxack_reg;
    assign busy     = (state != BYTE_IDLE);
    assign tip      = (state != BYTE_IDLE);

endmodule
