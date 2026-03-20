`timescale 1ns/1ps

module direct_test;

    reg clk, rst_n;
    reg [2:0] addr;
    reg [7:0] wdata;
    wire [7:0] rdata;
    reg wr_en, rd_en;
    wire irq;
    wire scl_bus, sda_bus;
    wire scl_o, scl_oen, sda_o, sda_oen;

    pullup(scl_bus);
    pullup(sda_bus);

    assign scl_bus = scl_oen ? 1'bz : 1'b0;
    assign sda_bus = sda_oen ? 1'bz : 1'b0;

    i2c_controller_top dut (
        .clk(clk), .rst_n(rst_n),
        .addr(addr), .wdata(wdata), .rdata(rdata),
        .wr_en(wr_en), .rd_en(rd_en), .irq(irq),
        .scl_i(scl_bus), .scl_o(scl_o), .scl_oen(scl_oen),
        .sda_i(sda_bus), .sda_o(sda_o), .sda_oen(sda_oen)
    );

    i2c_slave_model slave (
        .clk(clk), .rst_n(rst_n),
        .scl(scl_bus), .sda(sda_bus),
        .slave_addr(7'h50),
        .rx_data(), .rx_valid(), .tx_data(8'hA5), .tx_ready(),
        .stretch_enable(1'b0), .stretch_cycles(16'd0)
    );

    initial clk = 0;
    always #10 clk = ~clk;

    task write_reg(input [2:0] a, input [7:0] d);
        @(posedge clk);
        addr = a; wdata = d; wr_en = 1;
        @(posedge clk);
        wr_en = 0;
    endtask

    task read_reg(input [2:0] a, output [7:0] d);
        @(posedge clk);
        addr = a; rd_en = 1;
        @(posedge clk);
        d = rdata;
        rd_en = 0;
    endtask

    task wait_irq;
        integer cnt;
        cnt = 0;
        while (!irq && cnt < 200000) begin
            @(posedge clk);
            cnt = cnt + 1;
        end
        if (cnt >= 200000) $display("TIMEOUT waiting for IRQ at %t", $time);
    endtask

    reg [7:0] sr;

    initial begin
        $dumpfile("direct_test.vcd");
        $dumpvars(0, direct_test);
        
        rst_n = 0; addr = 0; wdata = 0; wr_en = 0; rd_en = 0;
        #200;
        rst_n = 1;
        #100;

        // Configure: prescale=0x000F, enable
        write_reg(3'h0, 8'h0F);  // PRERlo
        write_reg(3'h1, 8'h00);  // PRERhi
        write_reg(3'h2, 8'hC0);  // CTR: EN=1, IEN=1

        $display("=== WRITE 0xAA to slave 0x50 ===");

        // Send START + address
        write_reg(3'h3, 8'hA0);  // TXR: 0x50<<1 | 0 (write)
        write_reg(3'h4, 8'h90);  // CR: STA + WR
        wait_irq;
        read_reg(3'h4, sr);
        write_reg(3'h4, 8'h01);  // IACK
        $display("After addr: SR=0x%02h RxACK=%b", sr, sr[7]);

        // Send data byte 0xAA with STOP
        write_reg(3'h3, 8'hAA);  // TXR: data
        write_reg(3'h4, 8'h50);  // CR: STO + WR
        wait_irq;
        read_reg(3'h4, sr);
        write_reg(3'h4, 8'h01);  // IACK
        $display("After data: SR=0x%02h RxACK=%b", sr, sr[7]);

        #50000;

        $display("=== READ 1 byte from slave 0x50 ===");

        // Send START + address (read)
        write_reg(3'h3, 8'hA1);  // TXR: 0x50<<1 | 1 (read)
        write_reg(3'h4, 8'h90);  // CR: STA + WR
        wait_irq;
        read_reg(3'h4, sr);
        write_reg(3'h4, 8'h01);  // IACK
        $display("After read addr: SR=0x%02h RxACK=%b", sr, sr[7]);

        // Read data byte with NACK + STOP
        write_reg(3'h4, 8'h68);  // CR: STO + RD + ACK(NACK)
        wait_irq;
        read_reg(3'h4, sr);
        write_reg(3'h4, 8'h01);  // IACK
        read_reg(3'h3, sr);      // Read RXR
        $display("Read data: 0x%02h (expected 0xAA)", sr);

        #10000;
        $finish;
    end

    // Monitor bus
    always @(scl_bus or sda_bus) begin
        if ($time > 300 && $time < 4000000)
            $display("[BUS] t=%0t SCL=%b SDA=%b scl_oen=%b sda_oen=%b sl_sta=%b sl_sto=%b sl_state=%0d sl_sr=%02h sl_bit=%0d sl_acc=%b",
                $time, scl_bus, sda_bus, scl_oen, sda_oen, slave.sta, slave.sto, slave.state, slave.sr, slave.bit_cnt, slave.acc_done);
    end
    
    // Monitor byte_ctrl
    reg [2:0] prev_byte_state = 0;
    always @(posedge clk) begin
        if (dut.byte_ctrl.state != prev_byte_state) begin
            $display("[BYTE] t=%0t state=%0d->%0d shift=%02h bitcnt=%0d din=%b wr=%b sta=%b",
                $time, prev_byte_state, dut.byte_ctrl.state, 
                dut.byte_ctrl.shift_reg, dut.byte_ctrl.bit_cnt,
                dut.byte_ctrl.bit_din, dut.byte_ctrl.cmd_write_r, dut.byte_ctrl.cmd_start_r);
            prev_byte_state <= dut.byte_ctrl.state;
        end
    end
    
    // Monitor bit_ctrl
    reg [4:0] prev_bit_state = 0;
    always @(posedge clk) begin
        if (dut.byte_ctrl.bit_ctrl.state != prev_bit_state && $time < 30000000) begin
            $display("[BIT]  t=%0t state=%0d->%0d din=%b sda_oen=%b scl_oen=%b",
                $time, prev_bit_state, dut.byte_ctrl.bit_ctrl.state,
                dut.byte_ctrl.bit_din, sda_oen, scl_oen);
            prev_bit_state <= dut.byte_ctrl.bit_ctrl.state;
        end
    end

endmodule