//-----------------------------------------------------------------------------
// File: tb_top.sv
// Purpose: Top-level testbench module with slave BFM and competing master
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_top;

    import uvm_pkg::*;
    import tb_pkg::*;
    
    bit clk;
    bit rst_n;
    
    wire scl_bus;
    wire sda_bus;
    
    pullup(scl_bus);
    pullup(sda_bus);
    
    i2c_interface i2c_if(clk);
    
    assign scl_bus = i2c_if.scl_oen ? 1'bz : 1'b0;
    assign sda_bus = i2c_if.sda_oen ? 1'bz : 1'b0;
    
    i2c_controller_top dut (
        .clk     (clk),
        .rst_n   (i2c_if.rst_n),
        .addr    (i2c_if.addr),
        .wdata   (i2c_if.wdata),
        .rdata   (i2c_if.rdata),
        .wr_en   (i2c_if.wr_en),
        .rd_en   (i2c_if.rd_en),
        .irq     (i2c_if.irq),
        .scl_i   (scl_bus),
        .scl_o   (i2c_if.scl_o),
        .scl_oen (i2c_if.scl_oen),
        .sda_i   (sda_bus),
        .sda_o   (i2c_if.sda_o),
        .sda_oen (i2c_if.sda_oen)
    );
    
    wire [7:0] slave_rx_data;
    wire slave_rx_valid;
    wire slave_tx_ready;
    reg [7:0] slave_tx_data;
    
    i2c_slave_model slave (
        .clk            (clk),
        .rst_n          (rst_n),
        .scl            (scl_bus),
        .sda            (sda_bus),
        .slave_addr     (7'h50),
        .rx_data        (slave_rx_data),
        .rx_valid       (slave_rx_valid),
        .tx_data        (slave_tx_data),
        .tx_ready       (slave_tx_ready),
        .stretch_enable (i2c_if.slave_stretch_enable),
        .stretch_cycles (i2c_if.slave_stretch_cycles)
    );
    
    reg [7:0] master2_tx_data;
    
    i2c_master_bfm master2 (
        .clk            (clk),
        .rst_n          (rst_n),
        .scl            (scl_bus),
        .sda            (sda_bus),
        .go             (i2c_if.master2_go),
        .slave_addr     (i2c_if.master2_addr),
        .rw             (i2c_if.master2_rw),
        .done           (i2c_if.master2_done),
        .arb_lost_det   (i2c_if.master2_arb_lost),
        .tx_data        (master2_tx_data),
        .rx_data        (),
        .compete_enable (i2c_if.master2_compete_enable)
    );
    
    i2c_protocol_checker protocol_chk (
        .clk     (clk),
        .scl     (scl_bus),
        .sda     (sda_bus),
        .scl_oen (i2c_if.scl_oen),
        .sda_oen (i2c_if.sda_oen)
    );

    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    initial begin
        rst_n = 0;
        i2c_if.rst_n = 0;
        #100;
        rst_n = 1;
        i2c_if.rst_n = 1;
    end

    initial begin
        i2c_if.addr  = 3'b000;
        i2c_if.wdata = 8'h00;
        i2c_if.wr_en = 1'b0;
        i2c_if.rd_en = 1'b0;
        i2c_if.slave_stretch_enable = 1'b0;
        i2c_if.slave_stretch_cycles = 16'd0;
        i2c_if.master2_go = 1'b0;
        i2c_if.master2_addr = 7'h00;
        i2c_if.master2_rw = 1'b0;
        i2c_if.master2_compete_enable = 1'b0;
        slave_tx_data = 8'hA5;
        master2_tx_data = 8'hFF;
    end

    initial begin
        uvm_config_db#(virtual i2c_interface)::set(null, "uvm_test_top.env.master_agent*", "vif", i2c_if);
        run_test();
    end

    always @(posedge clk) begin
        if (i2c_if.wr_en) begin
            $display("[%t] WRITE: addr=%h wdata=%h | DUT.rst_n=%b reg.rst_n=%b prerlo=%h ctr=%h",
                     $time, i2c_if.addr, i2c_if.wdata, 
                     dut.rst_n, dut.reg_file.rst_n, 
                     dut.reg_file.prerlo_reg, dut.reg_file.ctr_reg);
        end
    end
    
    always @(posedge slave_rx_valid) begin
        $display("[SLAVE] Received data: 0x%02h", slave_rx_data);
    end
    
    always @(posedge slave_tx_ready) begin
        slave_tx_data = slave_tx_data + 1;
    end

    initial begin
        #50000000;
        $display("[TB_TOP] Simulation timeout reached");
        $finish;
    end
    
    // Bus debug monitor
    reg scl_prev, sda_prev;
    always @(posedge clk) begin
        if ($time < 30000000) begin
            if (scl_bus !== scl_prev || sda_bus !== sda_prev) begin
                $display("[BUS] t=%0t SCL=%b SDA=%b scl_oen=%b sda_oen=%b dut_shift=%02h dut_state=%0d bit_state=%0d",
                    $time, scl_bus, sda_bus, 
                    dut.scl_oen, dut.sda_oen,
                    dut.byte_ctrl.shift_reg, dut.byte_ctrl.state, dut.byte_ctrl.bit_ctrl.state);
            end
            scl_prev <= scl_bus;
            sda_prev <= sda_bus;
        end
    end

endmodule