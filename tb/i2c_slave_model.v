`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////
// I2C Slave Model: Synchronous sampling with proper ACK cycle handling
////////////////////////////////////////////////////////////////////////

module i2c_slave_model (
    input  wire        clk,
    input  wire        rst_n,
    inout  wire        scl,
    inout  wire        sda,
    input  wire [6:0]  slave_addr,
    output wire [7:0]  rx_data,
    output reg         rx_valid,
    input  wire [7:0]  tx_data,
    output reg         tx_ready,
    input  wire        stretch_enable,
    input  wire [15:0] stretch_cycles
);

    reg [7:0] data_mem [0:255];
    reg [7:0] mem_ptr;
    reg [7:0] tx_shift;
    reg [7:0] rx_data_reg;

    reg [7:0] sr;
    reg sda_o;
    reg [3:0] bit_cnt;  // 0-7 = data bits
    reg rw;
    reg master_ack;     // Latched ACK from master during read ACK phase

    reg scl_prev, sda_prev;
    reg sda_o_prev;
    wire scl_rise = scl && !scl_prev;
    wire scl_fall = !scl && scl_prev;
    wire sda_fall = !sda && sda_prev;
    wire sda_rise = sda && !sda_prev;
    // Filter out SDA transitions caused by this slave releasing SDA
    wire self_release = sda_o && !sda_o_prev;
    wire start_det = sda_fall && scl && scl_prev;
    wire stop_det  = sda_rise && scl && scl_prev && !self_release;

    localparam S_IDLE     = 3'd0;
    localparam S_ADDR     = 3'd1;
    localparam S_ADDR_ACK = 3'd2;
    localparam S_WRITE    = 3'd3;
    localparam S_WRITE_ACK= 3'd4;
    localparam S_READ     = 3'd5;
    localparam S_READ_ACK = 3'd6;

    reg [2:0] state;

    integer i;
    initial begin
        for (i = 0; i < 256; i = i + 1) data_mem[i] = 8'h00;
        mem_ptr = 0;
        tx_shift = 0;
        rx_data_reg = 0;
        sda_o = 1;
        state = S_IDLE;
        bit_cnt = 0;
        rw = 0;
        master_ack = 0;
        scl_prev = 1;
        sda_prev = 1;
        sda_o_prev = 1;
    end

    always @(posedge clk) begin
        scl_prev <= scl;
        sda_prev <= sda;
        sda_o_prev <= sda_o;

        rx_valid <= 0;
        tx_ready <= 0;

        // START condition - can happen in any state (repeated START)
        if (start_det) begin
            $display("[SLAVE] START at t=%0t", $time);
            state <= S_ADDR;
            bit_cnt <= 0;
            sr <= 0;
            sda_o <= 1;  // release SDA
        end
        // STOP condition
        else if (stop_det) begin
            $display("[SLAVE] STOP at t=%0t", $time);
            state <= S_IDLE;
            sda_o <= 1;
            mem_ptr <= 0;
        end
        else begin
            case (state)
                S_IDLE: begin
                    sda_o <= 1;
                end

                // Receive 8 address bits
                S_ADDR: begin
                    if (scl_rise) begin
                        sr <= {sr[6:0], sda};
                        bit_cnt <= bit_cnt + 1;
                    end
                    if (bit_cnt == 8 && scl_fall) begin
                        // Address byte complete, check match
                        if (sr[7:1] == slave_addr) begin
                            $display("[SLAVE] Address match: 0x%02h rw=%b at t=%0t", sr[7:1], sr[0], $time);
                            sda_o <= 0;  // Drive ACK
                            rw <= sr[0];
                            state <= S_ADDR_ACK;
                        end else begin
                            $display("[SLAVE] Address mismatch: got 0x%02h, expected 0x%02h", sr[7:1], slave_addr);
                            state <= S_IDLE;
                            sda_o <= 1;
                        end
                    end
                end

                // ACK cycle for address
                S_ADDR_ACK: begin
                    // Hold SDA=0 (ACK) through entire SCL HIGH phase
                    if (scl_fall) begin
                        sda_o <= 1;  // Release SDA after SCL falls
                        bit_cnt <= 0;
                        sr <= 0;
                        if (rw) begin
                            // Read: slave sends data
                            tx_shift <= data_mem[mem_ptr];
                            sda_o <= data_mem[mem_ptr][7];  // Drive first bit immediately
                            state <= S_READ;
                            $display("[SLAVE] Read mode: sending 0x%02h from mem[%0d]", data_mem[mem_ptr], mem_ptr);
                        end else begin
                            // Write: slave receives data
                            sda_o <= 1;  // Release SDA for master to drive
                            state <= S_WRITE;
                        end
                    end
                end

                // Receive 8 data bits from master
                S_WRITE: begin
                    if (scl_rise) begin
                        sr <= {sr[6:0], sda};
                        bit_cnt <= bit_cnt + 1;
                        $display("[SLAVE] WRITE bit %0d: sda=%b sr_next=%02h t=%0t", bit_cnt, sda, {sr[6:0], sda}, $time);
                    end
                    if (bit_cnt == 8 && scl_fall) begin
                        // Data byte received
                        data_mem[mem_ptr] <= sr;
                        rx_data_reg <= sr;
                        rx_valid <= 1;
                        mem_ptr <= mem_ptr + 1;
                        sda_o <= 0;  // Drive ACK
                        state <= S_WRITE_ACK;
                        $display("[SLAVE] Write data: 0x%02h stored at mem[%0d] t=%0t", sr, mem_ptr, $time);
                    end
                end

                // ACK cycle for write data
                S_WRITE_ACK: begin
                    // Hold SDA=0 (ACK) through entire SCL HIGH phase
                    if (scl_fall) begin
                        sda_o <= 1;  // Release SDA after SCL falls
                        bit_cnt <= 0;
                        sr <= 0;
                        state <= S_WRITE;
                    end
                end

                // Send 8 data bits to master
                // bit 7 driven at state entry (from S_ADDR_ACK or S_READ_ACK)
                // bits 6..0 driven on scl_fall using tx_shift[6] (next bit)
                S_READ: begin
                    if (scl_fall) begin
                        if (bit_cnt < 7) begin
                            sda_o <= tx_shift[6];  // Drive next bit
                            tx_shift <= {tx_shift[6:0], 1'b1};
                            bit_cnt <= bit_cnt + 1;
                        end else if (bit_cnt == 7) begin
                            // All 8 bits sent, release SDA for master ACK/NACK
                            sda_o <= 1;
                            state <= S_READ_ACK;
                        end
                    end
                end

                // Master ACK/NACK for read data
                // Master ACK/NACK for read data
                // Latch ACK on scl_rise (when master drives SDA), use on scl_fall
                S_READ_ACK: begin
                    if (scl_rise) begin
                        master_ack <= !sda;  // 1=ACK (SDA LOW), 0=NACK
                        if (!sda)
                            $display("[SLAVE] Master ACK on read at t=%0t", $time);
                        else
                            $display("[SLAVE] Master NACK on read at t=%0t", $time);
                    end
                    if (scl_fall) begin
                        mem_ptr <= mem_ptr + 1;
                        if (master_ack) begin
                            // Master sent ACK - send next byte
                            tx_shift <= data_mem[mem_ptr + 1];
                            sda_o <= data_mem[mem_ptr + 1][7];
                            bit_cnt <= 0;
                            state <= S_READ;
                            tx_ready <= 1;
                            $display("[SLAVE] Next read byte: 0x%02h from mem[%0d]", data_mem[mem_ptr + 1], mem_ptr + 1);
                        end else begin
                            // Master sent NACK - end of read
                            sda_o <= 1;
                            state <= S_IDLE;
                        end
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

    assign sda = sda_o ? 1'bz : 1'b0;
    assign rx_data = rx_data_reg;

endmodule
