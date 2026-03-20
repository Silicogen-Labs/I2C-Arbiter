//-----------------------------------------------------------------------------
// Module: i2c_register_file
// Purpose: Host-accessible registers for I2C controller
// Author: SilicogenAI
// Date: 2026-03-15
// Description:
//   Implements the register map:
//   - PRERlo (0x00): Clock prescaler low byte, reset 0xFF
//   - PRERhi (0x01): Clock prescaler high byte, reset 0xFF
//   - CTR    (0x02): Control register (EN bit 7, IEN bit 6), reset 0x00
//   - TXR    (0x03): Transmit register (write only)
//   - RXR    (0x03): Receive register (read only)
//   - CR     (0x04): Command register (write only)
//     - STA (bit 7): Generate START
//     - STO (bit 6): Generate STOP
//     - RD  (bit 5): Read from slave
//     - WR  (bit 4): Write to slave
//     - ACK (bit 3): ACK/NACK control (0=ACK, 1=NACK)
//     - IACK(bit 0): Interrupt acknowledge
//   - SR     (0x04): Status register (read only)
//     - RxACK(bit 7): Received ACK (0=ACK, 1=NACK)
//     - BUSY (bit 6): Bus busy
//     - AL   (bit 5): Arbitration lost
//     - TIP  (bit 1): Transfer in progress
//     - IF   (bit 0): Interrupt flag
//-----------------------------------------------------------------------------

module i2c_register_file (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [2:0]  addr,
    input  wire [7:0]  wdata,
    output reg  [7:0]  rdata,
    input  wire        wr_en,
    input  wire        rd_en,
    output wire [15:0] prescale,
    output wire        core_en,
    output wire        irq_en,
    output wire [7:0]  txr,
    input  wire [7:0]  rxr,
    output reg         cmd_sta,
    output reg         cmd_sto,
    output reg         cmd_rd,
    output reg         cmd_wr,
    output reg         cmd_ack,
    input  wire        status_rxack,
    input  wire        status_busy,
    input  wire        status_al,
    input  wire        status_tip,
    input  wire        status_if,
    output wire        irq
);

    reg [7:0]  prerlo_reg;
    reg [7:0]  prerhi_reg;
    reg [7:0]  ctr_reg;
    reg [7:0]  txr_reg;
    reg        sr_al;
    reg        sr_if;

    wire       iack;

    assign prescale = {prerhi_reg, prerlo_reg};
    assign core_en  = ctr_reg[7];
    assign irq_en   = ctr_reg[6];
    assign txr      = txr_reg;
    assign iack     = wr_en && (addr == 3'h4) && wdata[0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            prerlo_reg <= 8'hFF;
            prerhi_reg <= 8'hFF;
            ctr_reg    <= 8'h00;
            txr_reg    <= 8'h00;
        end else if (wr_en) begin
            case (addr)
                3'h0: prerlo_reg <= wdata;
                3'h1: prerhi_reg <= wdata;
                3'h2: ctr_reg    <= wdata;
                3'h3: txr_reg    <= wdata;
                default: ;
            endcase
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cmd_sta <= 1'b0;
            cmd_sto <= 1'b0;
            cmd_rd  <= 1'b0;
            cmd_wr  <= 1'b0;
            cmd_ack <= 1'b0;
        end else begin
            cmd_sta <= 1'b0;
            cmd_sto <= 1'b0;
            cmd_rd  <= 1'b0;
            cmd_wr  <= 1'b0;
            cmd_ack <= 1'b0;
            if (wr_en && (addr == 3'h4)) begin
                cmd_sta <= wdata[7];
                cmd_sto <= wdata[6];
                cmd_rd  <= wdata[5];
                cmd_wr  <= wdata[4];
                cmd_ack <= wdata[3];
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sr_al <= 1'b0;
            sr_if <= 1'b0;
        end else begin
            if (status_al)
                sr_al <= 1'b1;
            else if (iack)
                sr_al <= 1'b0;

            if (status_if || status_al)
                sr_if <= 1'b1;
            else if (iack)
                sr_if <= 1'b0;
        end
    end

    always @(*) begin
        rdata = 8'h00;
        if (rd_en) begin
            case (addr)
                3'h0: rdata = prerlo_reg;
                3'h1: rdata = prerhi_reg;
                3'h2: rdata = ctr_reg;
                3'h3: rdata = rxr;
                3'h4: rdata = {status_rxack, status_busy, sr_al, 3'b000, status_tip, sr_if};
                default: rdata = 8'h00;
            endcase
        end
    end

    assign irq = sr_if && irq_en;

endmodule