//-----------------------------------------------------------------------------
// File: i2c_coverage.sv
// Purpose: UVM coverage collector with comprehensive coverage model
// Author: SilicogenAI
// Date: 2026-03-15
//-----------------------------------------------------------------------------


class i2c_coverage extends uvm_subscriber #(i2c_transaction);

    `uvm_component_utils(i2c_coverage)

    covergroup i2c_cg with function sample(i2c_transaction t);
        cp_rw: coverpoint t.rw {
            bins write = {0};
            bins read  = {1};
        }
        
        cp_addr: coverpoint t.slave_addr {
            bins addr_50 = {7'h50};
            bins addr_51 = {7'h51};
            bins addr_low  = {[7'h00:7'h3F]};
            bins addr_mid  = {[7'h40:7'h7F]};
            bins addr_high = {[7'h80:7'hBF]};
        }
        
        cp_data_size: coverpoint t.data.size() {
            bins single   = {1};
            bins sz_small = {[2:4]};
            bins sz_medium = {[5:8]};
            bins sz_large = {[9:16]};
        }
        
        cp_start: coverpoint t.generate_start {
            bins with_start    = {1};
            bins without_start = {0};
        }
        
        cp_stop: coverpoint t.generate_stop {
            bins with_stop    = {1};
            bins without_stop = {0};
        }
        
        cp_stretch: coverpoint t.stretch_enable {
            bins no_stretch = {0};
            bins stretch    = {1};
        }
        
        cp_stretch_cycles: coverpoint t.stretch_cycles {
            bins no_stretch = {0};
            bins short_stretch = {[1:100]};
            bins medium_stretch = {[101:500]};
            bins long_stretch = {[501:2000]};
        }
        
        cp_data_values: coverpoint t.data[0] {
            bins zero = {8'h00};
            bins ones = {8'hFF};
            bins aa = {8'hAA};
            bins _55 = {8'h55};
            bins other = default;
        }
        
        cross_rw_size: cross cp_rw, cp_data_size;
        cross_addr_rw: cross cp_addr, cp_rw;
    endgroup
    
    covergroup i2c_error_cg with function sample(i2c_transaction t);
        cp_error: coverpoint t.error {
            bins no_error = {0};
            bins error    = {1};
        }
        
        cp_arb_lost: coverpoint t.arbitration_lost {
            bins no_arb = {0};
            bins arb    = {1};
        }
    endgroup

    function new(string name = "i2c_coverage", uvm_component parent = null);
        super.new(name, parent);
        i2c_cg = new();
        i2c_error_cg = new();
    endfunction

    function void write(i2c_transaction t);
        i2c_cg.sample(t);
        i2c_error_cg.sample(t);
    endfunction

    function void report_phase(uvm_phase phase);
        real func_cov = i2c_cg.get_coverage();
        real err_cov = i2c_error_cg.get_coverage();
        real total_cov = (func_cov + err_cov) / 2.0;
        
        `uvm_info("COVERAGE", 
            $sformatf("\n  Functional coverage: %.2f%%\n  Error coverage: %.2f%%\n  Combined: %.2f%%", 
                func_cov, err_cov, total_cov), 
            UVM_LOW)
    endfunction

endclass