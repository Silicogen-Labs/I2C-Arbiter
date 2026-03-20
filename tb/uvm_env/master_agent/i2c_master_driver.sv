//-----------------------------------------------------------------------------
// File: i2c_master_driver.sv
// Purpose: UVM driver for I2C master host interface
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_master_driver extends uvm_driver #(i2c_transaction);

    virtual i2c_interface vif;
    uvm_analysis_port #(i2c_transaction) ap;
    
    `uvm_component_utils(i2c_master_driver)

    function new(string name = "i2c_master_driver", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual i2c_interface)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "Virtual interface not set for driver")
        ap = new("ap", this);
    endfunction

    task run_phase(uvm_phase phase);
        forever begin
            seq_item_port.get_next_item(req);
            drive_transaction(req);
            seq_item_port.item_done();
        end
    endtask

    task drive_transaction(i2c_transaction txn);
        bit [7:0] sr;
        bit [7:0] cr;
        int timeout;
        
        txn.error = 0;
        txn.arbitration_lost = 0;

        `uvm_info("DRIVER", $sformatf("Starting transaction: addr=0x%02h rw=%b", txn.slave_addr, txn.rw), UVM_MEDIUM)

        // DEBUG: Check if controller is enabled
        `uvm_info("DRIVER", $sformatf("irq=%b at start", vif.irq), UVM_MEDIUM)

        if (txn.generate_start) begin
            vif.write_reg(3'h3, {txn.slave_addr, txn.rw});
            vif.write_reg(3'h4, 8'h90);
            
            timeout = 0;
            while (!vif.irq && timeout < 100000) begin
                @(vif.cb);
                timeout++;
                if (timeout % 10000 == 0)
                    `uvm_info("DRIVER", $sformatf("Waiting for IRQ... timeout=%0d irq=%b", timeout, vif.irq), UVM_MEDIUM)
            end
            
            if (timeout >= 100000) begin
                `uvm_error("DRIVER", "Timeout waiting for IRQ after START")
                txn.error = 1;
                return;
            end
            
            vif.read_reg(3'h4, sr);
            vif.write_reg(3'h4, 8'h01);
            
            if (sr[5]) begin
                txn.arbitration_lost = 1;
                `uvm_info("DRIVER", "Arbitration lost during address phase", UVM_MEDIUM)
                return;
            end
            
            if (sr[7]) begin
                `uvm_info("DRIVER", "NACK on address", UVM_MEDIUM)
                txn.error = 1;
            end else begin
                `uvm_info("DRIVER", "ACK received on address", UVM_MEDIUM)
            end
        end

        foreach (txn.data[i]) begin
            bit is_last = (i == txn.data.size() - 1);
            
            `uvm_info("DRIVER", $sformatf("Byte %0d: rw=%b is_last=%b", i, txn.rw, is_last), UVM_HIGH)
            
            if (txn.rw == 0) begin
                vif.write_reg(3'h3, txn.data[i]);
                cr = is_last && txn.generate_stop ? 8'h50 : 8'h10;
                vif.write_reg(3'h4, cr);
            end else begin
                if (is_last && txn.generate_stop)
                    cr = 8'h68;  // STO + RD + ACK (NACK on last)
                else if (is_last)
                    cr = 8'h28;  // RD + ACK (NACK on last)
                else
                    cr = 8'h20;  // RD only
                `uvm_info("DRIVER", $sformatf("Read byte %0d: writing CR=%02h", i, cr), UVM_MEDIUM)
                vif.write_reg(3'h4, cr);
            end
            
            timeout = 0;
            while (!vif.irq && timeout < 100000) begin
                @(vif.cb);
                timeout++;
            end
            
            if (timeout >= 100000) begin
                `uvm_error("DRIVER", $sformatf("Timeout waiting for IRQ on byte %0d", i))
                txn.error = 1;
                return;
            end
            
            vif.read_reg(3'h4, sr);
            vif.write_reg(3'h4, 8'h01);
            
            if (txn.rw == 0 && sr[7]) begin
                `uvm_info("DRIVER", $sformatf("NACK on data byte %0d", i), UVM_MEDIUM)
            end else if (txn.rw == 1) begin
                bit [7:0] rx_data;
                vif.read_reg(3'h3, rx_data);
                txn.received_data.push_back(rx_data);
                `uvm_info("DRIVER", $sformatf("Read data: 0x%02h", rx_data), UVM_HIGH)
            end
        end

        if (txn.generate_stop && !txn.arbitration_lost && txn.rw == 0 && txn.data.size() == 0) begin
            vif.write_reg(3'h4, 8'h40);
            
            timeout = 0;
            while (!vif.irq && timeout < 100000) begin
                @(vif.cb);
                timeout++;
            end
            
            vif.write_reg(3'h4, 8'h01);
            `uvm_info("DRIVER", "STOP condition sent", UVM_MEDIUM)
        end
        
        `uvm_info("DRIVER", $sformatf("Transaction complete: %s", txn.convert2string()), UVM_MEDIUM)
        
        ap.write(txn);
    endtask

endclass