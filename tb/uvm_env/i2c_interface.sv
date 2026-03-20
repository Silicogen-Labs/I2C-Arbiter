//-----------------------------------------------------------------------------
// File: i2c_interface.sv
// Purpose: Virtual interface for I2C controller DUT
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------

interface i2c_interface(input bit clk);

    // Signals driven by testbench
    bit rst_n;
    bit [2:0] addr;
    bit [7:0] wdata;
    bit wr_en;
    bit rd_en;

    // Signals driven by DUT (must be wire/net type)
    wire [7:0] rdata;
    wire irq;
    wire scl_o;
    wire scl_oen;
    wire sda_o;
    wire sda_oen;
    
    // Test control signals for slave stretching
    bit slave_stretch_enable;
    bit [15:0] slave_stretch_cycles;
    
    // Test control signals for competing master (arbitration)
    bit master2_go;
    bit [6:0] master2_addr;
    bit master2_rw;
    bit master2_compete_enable;
    wire master2_done;
    wire master2_arb_lost;

    clocking cb @(posedge clk);
        default input #1step output #0;
        output rst_n;
        input rdata, irq;
        input scl_oen, sda_oen;
    endclocking

    task automatic write_reg(input bit [2:0] reg_addr, input bit [7:0] data);
        @(posedge clk);
        addr  <= reg_addr;
        wdata <= data;
        wr_en <= 1'b1;
        rd_en <= 1'b0;
        @(posedge clk);
        wr_en <= 1'b0;
        @(posedge clk);
    endtask

    task automatic read_reg(input bit [2:0] reg_addr, output bit [7:0] data);
        @(posedge clk);
        addr  <= reg_addr;
        wr_en <= 1'b0;
        rd_en <= 1'b1;
        @(posedge clk);
        data = rdata;
        rd_en <= 1'b0;
    endtask

    task automatic wait_irq();
        @(cb);
        while (cb.irq !== 1'b1) @(cb);
    endtask

endinterface