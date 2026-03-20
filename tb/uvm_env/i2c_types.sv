//-----------------------------------------------------------------------------
// File: i2c_types.sv
// Purpose: Type definitions for I2C UVM testbench
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------

typedef enum logic {
    I2C_WRITE = 1'b0,
    I2C_READ  = 1'b1
} i2c_direction_e;

typedef enum logic {
    ACK  = 1'b0,
    NACK = 1'b1
} i2c_ack_e;

typedef enum logic [2:0] {
    REG_PRERLO = 3'h0,
    REG_PRERHI = 3'h1,
    REG_CTR    = 3'h2,
    REG_TXR    = 3'h3,
    REG_CR     = 3'h4
} i2c_reg_addr_e;

typedef struct {
    bit [6:0]  addr;
    bit        rw;
    bit [7:0]  data[$];
    bit        ack_expected[$];
    bit        start;
    bit        stop;
    bit        nack_on_byte;
    int        stretch_cycles;
    bit        stretch_enable;
} i2c_transaction_s;

function automatic bit [7:0] make_addr_byte(bit [6:0] addr, i2c_direction_e dir);
    return {addr, dir};
endfunction

function automatic string direction_str(i2c_direction_e dir);
    return (dir == I2C_WRITE) ? "WRITE" : "READ";
endfunction