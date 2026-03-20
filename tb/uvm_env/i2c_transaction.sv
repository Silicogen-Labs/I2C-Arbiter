//-----------------------------------------------------------------------------
// File: i2c_transaction.sv
// Purpose: UVM transaction class for I2C operations
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_transaction extends uvm_sequence_item;

    rand bit [6:0]       slave_addr;
    rand bit             rw;
    rand bit [7:0]       data[];
    rand bit             generate_start;
    rand bit             generate_stop;
    rand bit             nack_on_last;
    rand int             stretch_cycles;
    rand bit             stretch_enable;
    rand bit             inject_nack;

    bit [7:0]            received_data[$];
    bit                  ack_status[$];
    bit                  arbitration_lost;
    bit                  error;

    constraint valid_data_size {
        data.size() inside {[1:16]};
    }

    constraint reasonable_stretch {
        stretch_cycles inside {0, 50, 200, 500, 1000};
    }

    constraint default_flags {
        generate_start == 1;
        generate_stop  == 1;
        nack_on_last   == (rw == 1);
        stretch_enable dist {0 := 80, 1 := 20};
        inject_nack dist {0 := 90, 1 := 10};
    }

    `uvm_object_utils(i2c_transaction)

    function new(string name = "i2c_transaction");
        super.new(name);
    endfunction

    function string convert2string();
        string s;
        s = $sformatf("slave_addr=0x%02h %s data_size=%0d", 
                      slave_addr, (rw==0)?"WRITE":"READ", data.size());
        if (received_data.size() > 0) begin
            s = {s, $sformatf(" received=%0d bytes", received_data.size())};
        end
        if (arbitration_lost) s = {s, " ARBITRATION_LOST"};
        return s;
    endfunction

endclass