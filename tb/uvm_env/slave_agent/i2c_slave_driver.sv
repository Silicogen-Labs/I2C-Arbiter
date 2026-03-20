//-----------------------------------------------------------------------------
// File: i2c_slave_driver.sv
// Purpose: UVM driver for I2C slave BFM (Bus Functional Model)
// Author: SilicogenAI
// Date: 2026-03-15
// Description:
//   Models I2C slave device behavior:
//   - Address matching
//   - ACK/NACK response
//   - Data read/write
//   - Clock stretching
//-----------------------------------------------------------------------------


class i2c_slave_driver extends uvm_driver #(i2c_transaction);

    virtual interface i2c_slave_interface vif;
    
    rand bit [6:0] slave_addr;
    bit [7:0] read_data_queue[$];
    bit [7:0] write_data_queue[$];
    
    int nack_after_byte = -1;
    int stretch_cycles = 0;
    bit stretch_enable = 0;
    int byte_count = 0;
    
    `uvm_component_utils(i2c_slave_driver)

    function new(string name = "i2c_slave_driver", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual i2c_slave_interface)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "Virtual interface not set for slave driver")
    endfunction

    task run_phase(uvm_phase phase);
        forever begin
            wait(vif.start_detected);
            byte_count = 0;
            handle_transaction();
        end
    endtask

    task handle_transaction();
        bit [7:0] addr_byte;
        bit rw_bit;
        bit addr_match;
        bit [7:0] data_byte;
        
        receive_byte(addr_byte);
        addr_match = (addr_byte[7:1] == slave_addr);
        rw_bit = addr_byte[0];
        
        if (addr_match) begin
            send_ack();
            `uvm_info("SLAVE", $sformatf("Address match: 0x%02h %s", slave_addr, rw_bit?"READ":"WRITE"), UVM_MEDIUM)
            
            if (rw_bit == 0) begin
                handle_write();
            end else begin
                handle_read();
            end
        end else begin
            send_nack();
        end
    endtask

    task handle_write();
        bit [7:0] data;
        
        forever begin
            receive_byte(data);
            byte_count++;
            
            if (nack_after_byte > 0 && byte_count >= nack_after_byte) begin
                send_nack();
                write_data_queue.push_back(data);
                `uvm_info("SLAVE", $sformatf("NACK after byte %0d: 0x%02h", byte_count, data), UVM_MEDIUM)
                return;
            end else begin
                send_ack();
                write_data_queue.push_back(data);
                `uvm_info("SLAVE", $sformatf("Received byte %0d: 0x%02h", byte_count, data), UVM_HIGH)
            end
            
            if (vif.stop_detected) return;
        end
    endtask

    task handle_read();
        bit [7:0] data;
        bit ack_received;
        
        forever begin
            if (read_data_queue.size() > 0) begin
                data = read_data_queue.pop_front();
            end else begin
                data = 8'hFF;
            end
            
            byte_count++;
            send_byte(data);
            `uvm_info("SLAVE", $sformatf("Sent byte %0d: 0x%02h", byte_count, data), UVM_HIGH)
            
            receive_ack_nack(ack_received);
            if (!ack_received) begin
                `uvm_info("SLAVE", "Master sent NACK, ending read", UVM_MEDIUM)
                return;
            end
            
            if (vif.stop_detected) return;
        end
    endtask

    task receive_byte(output bit [7:0] data);
        for (int i = 7; i >= 0; i--) begin
            wait(vif.scl_rising);
            data[i] = vif.sda;
        end
    endtask

    task send_byte(input bit [7:0] data);
        for (int i = 7; i >= 0; i--) begin
            @(vif.cb);
            vif.sda_oe = !data[i];
            wait(vif.scl_falling);
        end
    endtask

    task send_ack();
        wait(vif.scl_rising);
        vif.sda_oe = 1'b0;
        wait(vif.scl_falling);
        vif.sda_oe = 1'b1;
    endtask

    task send_nack();
        wait(vif.scl_rising);
        vif.sda_oe = 1'b1;
        wait(vif.scl_falling);
    endtask

    task receive_ack_nack(output bit ack);
        wait(vif.scl_rising);
        ack = (vif.sda == 0);
        wait(vif.scl_falling);
    endtask

    function void load_read_data(bit [7:0] data[$]);
        read_data_queue = data;
    endfunction

    function bit [7:0] get_write_data();
        if (write_data_queue.size() > 0)
            return write_data_queue.pop_front();
        return 8'h00;
    endfunction

endclass