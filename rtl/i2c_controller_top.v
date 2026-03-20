//-----------------------------------------------------------------------------
// Module: i2c_controller_top
// Purpose: Top-level I2C controller integration
// Author: SilicogenAI
// Date: 2026-03-15
// Description:
//   Integrates all I2C controller components:
//   - Register file for host interface
//   - Clock generator for SCL timing
//   - Byte controller for data transfer
//   - Bus synchronizer for signal conditioning
//
//   Open-drain bus modeling:
//   - scl_o/sda_o: Always 0 (open-drain can only pull LOW)
//   - scl_oen/sda_oen: Output enable (1=release/tri-state, 0=drive LOW)
//-----------------------------------------------------------------------------

module i2c_controller_top (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [2:0]  addr,
    input  wire [7:0]  wdata,
    output wire [7:0]  rdata,
    input  wire        wr_en,
    input  wire        rd_en,
    output wire        irq,
    input  wire        scl_i,
    output wire        scl_o,
    output wire        scl_oen,
    input  wire        sda_i,
    output wire        sda_o,
    output wire        sda_oen
);

    wire [15:0] prescale;
    wire        core_en;
    wire        irq_en;
    wire [7:0]  txr;
    wire [7:0]  rxr;
    wire        cmd_sta;
    wire        cmd_sto;
    wire        cmd_rd;
    wire        cmd_wr;
    wire        cmd_ack;
    wire        status_rxack;
    wire        status_busy;
    wire        status_al;
    wire        status_tip;
    wire        status_if;

    wire        scl_sync;
    wire        sda_sync;
    wire        scl_rise;
    wire        scl_fall;
    wire        sda_rise;
    wire        sda_fall;

    wire        cnt0;
    wire        cnt1;
    wire        cnt2;
    wire        cnt3;
    wire        clk_en;

    wire        byte_scl_oen;
    wire        byte_sda_oen;
    wire        byte_done;
    wire        byte_arb_lost;
    wire        byte_rxack;
    wire        byte_busy;
    wire        byte_tip;

    wire        slave_wait;

    reg         bus_busy_reg;

    wire        start_detect;
    wire        stop_detect;

    assign start_detect = sda_fall && scl_sync;
    assign stop_detect  = sda_rise && scl_sync;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bus_busy_reg <= 1'b0;
        end else begin
            if (start_detect)
                bus_busy_reg <= 1'b1;
            else if (stop_detect)
                bus_busy_reg <= 1'b0;
        end
    end

    i2c_bus_sync bus_sync (
        .clk      (clk),
        .rst_n    (rst_n),
        .scl_i    (scl_i),
        .sda_i    (sda_i),
        .scl_sync (scl_sync),
        .sda_sync (sda_sync),
        .scl_rise (scl_rise),
        .scl_fall (scl_fall),
        .sda_rise (sda_rise),
        .sda_fall (sda_fall)
    );

    i2c_register_file reg_file (
        .clk         (clk),
        .rst_n       (rst_n),
        .addr        (addr),
        .wdata       (wdata),
        .rdata       (rdata),
        .wr_en       (wr_en),
        .rd_en       (rd_en),
        .prescale    (prescale),
        .core_en     (core_en),
        .irq_en      (irq_en),
        .txr         (txr),
        .rxr         (rxr),
        .cmd_sta     (cmd_sta),
        .cmd_sto     (cmd_sto),
        .cmd_rd      (cmd_rd),
        .cmd_wr      (cmd_wr),
        .cmd_ack     (cmd_ack),
        .status_rxack(status_rxack),
        .status_busy (status_busy),
        .status_al   (status_al),
        .status_tip  (status_tip),
        .status_if   (status_if),
        .irq         (irq)
    );

    assign slave_wait = byte_scl_oen && !scl_sync;

    i2c_clock_gen clock_gen (
        .clk        (clk),
        .rst_n      (rst_n),
        .prescale   (prescale),
        .en         (core_en),
        .slave_wait (slave_wait),
        .cnt0       (cnt0),
        .cnt1       (cnt1),
        .cnt2       (cnt2),
        .cnt3       (cnt3),
        .clk_en     (clk_en)
    );

    i2c_byte_ctrl byte_ctrl (
        .clk       (clk),
        .rst_n     (rst_n),
        .en        (core_en),
        .cnt0      (cnt0),
        .cnt1      (cnt1),
        .cnt2      (cnt2),
        .cnt3      (cnt3),
        .cmd_start (cmd_sta),
        .cmd_stop  (cmd_sto),
        .cmd_read  (cmd_rd),
        .cmd_write (cmd_wr),
        .txr       (txr),
        .ack_in    (cmd_ack),
        .scl_sync  (scl_sync),
        .sda_sync  (sda_sync),
        .rxr       (rxr),
        .scl_oen   (byte_scl_oen),
        .sda_oen   (byte_sda_oen),
        .done      (byte_done),
        .arb_lost  (byte_arb_lost),
        .rxack     (byte_rxack),
        .busy      (byte_busy),
        .tip       (byte_tip)
    );

    assign scl_oen    = core_en ? byte_scl_oen : 1'b1;
    assign sda_oen    = core_en ? byte_sda_oen : 1'b1;
    assign scl_o      = 1'b0;
    assign sda_o      = 1'b0;

    assign status_rxack = byte_rxack;
    assign status_busy  = bus_busy_reg;
    assign status_al    = byte_arb_lost;
    assign status_tip   = byte_tip;
    assign status_if    = byte_done;

endmodule