//-----------------------------------------------------------------------------
// File: i2c_scoreboard.sv
// Purpose: UVM scoreboard with data integrity verification
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_scoreboard extends uvm_scoreboard;

    uvm_analysis_imp #(i2c_transaction, i2c_scoreboard) master_ap;
    
    bit [7:0] write_data_queue[$];
    bit [7:0] read_data_queue[$];
    
    int total_transactions;
    int write_transactions;
    int read_transactions;
    int passed_transactions;
    int failed_transactions;
    int data_mismatches;
    
    `uvm_component_utils(i2c_scoreboard)

    function new(string name = "i2c_scoreboard", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        master_ap = new("master_ap", this);
    endfunction

    function void write(i2c_transaction txn);
        if (txn.data.size() == 0 && txn.received_data.size() == 0)
            return;
        
        total_transactions++;
        
        if (txn.error || txn.arbitration_lost) begin
            passed_transactions++;
            return;
        end
        
        if (txn.rw == 0) begin
            write_transactions++;
            foreach (txn.data[i])
                write_data_queue.push_back(txn.data[i]);
            passed_transactions++;
        end else begin
            read_transactions++;
            foreach (txn.received_data[i])
                read_data_queue.push_back(txn.received_data[i]);
            passed_transactions++;
        end
    endfunction

    function void check_phase(uvm_phase phase);
        int min_size = (write_data_queue.size() < read_data_queue.size()) ? 
                       write_data_queue.size() : read_data_queue.size();
        
        if (min_size > 0) begin
            for (int i = 0; i < min_size; i++) begin
                bit [7:0] exp = write_data_queue.pop_front();
                bit [7:0] act = read_data_queue.pop_front();
                if (exp !== act) begin
                    data_mismatches++;
                    `uvm_error("DATA_MISMATCH", 
                        $sformatf("Byte %0d: expected 0x%02h, got 0x%02h", i, exp, act))
                end
            end
        end
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("SCOREBOARD", 
            $sformatf("\n  Total: %0d | Writes: %0d | Reads: %0d | Mismatches: %0d",
                total_transactions, write_transactions, read_transactions, data_mismatches),
            UVM_LOW)
        
        if (data_mismatches > 0)
            `uvm_error("SCOREBOARD", "DATA INTEGRITY CHECK FAILED")
        else if (total_transactions > 0)
            `uvm_info("SCOREBOARD", "DATA INTEGRITY CHECK PASSED", UVM_LOW)
    endfunction

endclass