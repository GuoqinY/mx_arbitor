// Simplified testbench for pipelined arbiter_core - iverilog compatible
`timescale 1ns/1ps

module tb_simple_pipelined;

    // Parameters
    parameter IN_NUM         = 4;
    parameter OUT_NUM        = 2;
    parameter DATA_WIDTH     = 32;
    parameter ADDR_WIDTH     = 32;
    parameter IN_ID_WIDTH    = 2;
    parameter NO_IN_ID       = 0;
    parameter OUT_ADDR_OFFSET= 31;
    parameter VERB           = 0;

    // Derived
    parameter IN_NUM_WIDTH   = $clog2(IN_NUM) != 0 ? $clog2(IN_NUM) : 1;
    parameter OUT_ID_WIDTH   = IN_NUM_WIDTH + IN_ID_WIDTH - IN_ID_WIDTH*NO_IN_ID;

    // Clock/reset
    logic clk;
    logic rst_n;

    initial begin
        clk = 0;
        forever #5 clk = ~clk; // 100 MHz
    end

    // DUT I/O
    logic [IN_NUM-1:0]                 mst_rls_ctrl;
    logic [IN_NUM-1:0]                 mst_rls;
    logic [IN_NUM-1:0]                 mst_wr;
    logic [IN_NUM-1:0]                 mst_rd;
    logic [ADDR_WIDTH-1:0]             mst_addr [IN_NUM-1:0];
    logic [DATA_WIDTH-1:0]             mst_wdata [IN_NUM-1:0];
    logic [IN_ID_WIDTH-1:0]            mst_id [IN_NUM-1:0];
    logic [IN_NUM-1:0]                 mst_valid_ack;
    logic [IN_NUM-1:0]                 mst_valid;
    logic [IN_ID_WIDTH-1:0]            mst_valid_id [IN_NUM-1:0];
    logic [DATA_WIDTH-1:0]             mst_rdata [IN_NUM-1:0];
    logic [IN_NUM-1:0]                 mst_ack;

    logic [OUT_NUM-1:0]                slv_wr;
    logic [OUT_NUM-1:0]                slv_rd;
    logic [ADDR_WIDTH-1:0]             slv_addr [OUT_NUM-1:0];
    logic [DATA_WIDTH-1:0]             slv_wdata [OUT_NUM-1:0];
    logic [OUT_ID_WIDTH-1:0]           slv_id [OUT_NUM-1:0];
    logic [OUT_NUM-1:0]                slv_valid_ack;
    logic [OUT_NUM-1:0]                slv_valid;
    logic [OUT_ID_WIDTH-1:0]           slv_valid_id [OUT_NUM-1:0];
    logic [DATA_WIDTH-1:0]             slv_rdata [OUT_NUM-1:0];
    logic [OUT_NUM-1:0]                slv_ack;

    logic [3:0]                        o_ro_arb_core_err_sts;

    // DUT - PIPELINED VERSION
    arbiter_core_pipelined #(
        .IN_NUM(IN_NUM),
        .OUT_NUM(OUT_NUM),
        .DATA_WIDTH(DATA_WIDTH),
        .IN_ID_WIDTH(IN_ID_WIDTH),
        .NO_IN_ID(NO_IN_ID),
        .ADDR_WIDTH(ADDR_WIDTH),
        .OUT_ADDR_OFFSET(OUT_ADDR_OFFSET),
        .VERB(VERB)
    ) dut (
        .i_clk(clk),
        .i_rst_n(rst_n),
        .mst_rls_ctrl(mst_rls_ctrl),
        .mst_rls(mst_rls),
        .o_ro_arb_core_err_sts(o_ro_arb_core_err_sts),
        .mst_wr(mst_wr),
        .mst_rd(mst_rd),
        .mst_addr(mst_addr),
        .mst_wdata(mst_wdata),
        .mst_id(mst_id),
        .mst_valid_ack(mst_valid_ack),
        .mst_valid(mst_valid),
        .mst_valid_id(mst_valid_id),
        .mst_rdata(mst_rdata),
        .mst_ack(mst_ack),
        .slv_wr(slv_wr),
        .slv_rd(slv_rd),
        .slv_addr(slv_addr),
        .slv_wdata(slv_wdata),
        .slv_id(slv_id),
        .slv_valid_ack(slv_valid_ack),
        .slv_valid(slv_valid),
        .slv_valid_id(slv_valid_id),
        .slv_rdata(slv_rdata),
        .slv_ack(slv_ack)
    );

    // Configuration parameters with plusargs support
    int M0_REQ = 20, M1_REQ = 20, M2_REQ = 20, M3_REQ = 20;
    int M0_WR = 50, M1_WR = 50, M2_WR = 50, M3_WR = 50;
    int S0_RDY = 80, S1_RDY = 80;
    int RUNTIME = 1000;
    int SEED = 12345;

    // Counters
    int req_count [IN_NUM-1:0];
    int ack_count [IN_NUM-1:0];
    int slv_count [OUT_NUM-1:0];

    // Latency measurement
    int transaction_start_time [IN_NUM-1:0];
    int total_latency;
    int latency_samples;

    // Simple random function (iverilog compatible)
    function int simple_rand(int max_val);
        static int seed = 1;
        seed = (seed * 1103515245 + 12345) & 32'h7fffffff;
        return seed % max_val;
    endfunction

    // Apply plusargs
    initial begin
        if ($value$plusargs("M0_REQ=%d", M0_REQ)) $display("M0_REQ set to %d", M0_REQ);
        if ($value$plusargs("M1_REQ=%d", M1_REQ)) $display("M1_REQ set to %d", M1_REQ);
        if ($value$plusargs("M2_REQ=%d", M2_REQ)) $display("M2_REQ set to %d", M2_REQ);
        if ($value$plusargs("M3_REQ=%d", M3_REQ)) $display("M3_REQ set to %d", M3_REQ);
        
        if ($value$plusargs("M0_WR=%d", M0_WR)) $display("M0_WR set to %d", M0_WR);
        if ($value$plusargs("M1_WR=%d", M1_WR)) $display("M1_WR set to %d", M1_WR);
        if ($value$plusargs("M2_WR=%d", M2_WR)) $display("M2_WR set to %d", M2_WR);
        if ($value$plusargs("M3_WR=%d", M3_WR)) $display("M3_WR set to %d", M3_WR);
        
        if ($value$plusargs("S0_RDY=%d", S0_RDY)) $display("S0_RDY set to %d", S0_RDY);
        if ($value$plusargs("S1_RDY=%d", S1_RDY)) $display("S1_RDY set to %d", S1_RDY);
        
        if ($value$plusargs("RUNTIME=%d", RUNTIME)) $display("RUNTIME set to %d", RUNTIME);
        if ($value$plusargs("SEED=%d", SEED)) $display("SEED set to %d", SEED);
    end

    // Master stimulus generators with latency tracking
    always @(posedge clk) begin
        if (!rst_n) begin
            mst_wr <= 4'b0;
            mst_rd <= 4'b0;
            mst_valid <= 4'b0;
            for (int i = 0; i < IN_NUM; i++) begin
                mst_addr[i] <= 0;
                mst_wdata[i] <= 0;
                mst_id[i] <= i;
                req_count[i] <= 0;
                ack_count[i] <= 0;
                transaction_start_time[i] <= 0;
            end
            total_latency <= 0;
            latency_samples <= 0;
        end else begin
            // Master 0
            if (!mst_valid[0] && simple_rand(100) < M0_REQ) begin
                mst_valid[0] <= 1'b1;
                if (simple_rand(100) < M0_WR) begin
                    mst_wr[0] <= 1'b1;
                    mst_wdata[0] <= simple_rand(32'hffffffff);
                end else begin
                    mst_rd[0] <= 1'b1;
                end
                mst_addr[0] <= simple_rand(2) << OUT_ADDR_OFFSET | simple_rand(32'h1000);
                req_count[0] <= req_count[0] + 1;
                transaction_start_time[0] <= cycle_count;
            end
            if (mst_ack[0]) begin
                mst_valid[0] <= 1'b0;
                mst_wr[0] <= 1'b0;
                mst_rd[0] <= 1'b0;
                ack_count[0] <= ack_count[0] + 1;
                if (transaction_start_time[0] > 0) begin
                    total_latency <= total_latency + (cycle_count - transaction_start_time[0]);
                    latency_samples <= latency_samples + 1;
                    transaction_start_time[0] <= 0;
                end
            end

            // Master 1
            if (!mst_valid[1] && simple_rand(100) < M1_REQ) begin
                mst_valid[1] <= 1'b1;
                if (simple_rand(100) < M1_WR) begin
                    mst_wr[1] <= 1'b1;
                    mst_wdata[1] <= simple_rand(32'hffffffff);
                end else begin
                    mst_rd[1] <= 1'b1;
                end
                mst_addr[1] <= simple_rand(2) << OUT_ADDR_OFFSET | simple_rand(32'h1000);
                req_count[1] <= req_count[1] + 1;
                transaction_start_time[1] <= cycle_count;
            end
            if (mst_ack[1]) begin
                mst_valid[1] <= 1'b0;
                mst_wr[1] <= 1'b0;
                mst_rd[1] <= 1'b0;
                ack_count[1] <= ack_count[1] + 1;
                if (transaction_start_time[1] > 0) begin
                    total_latency <= total_latency + (cycle_count - transaction_start_time[1]);
                    latency_samples <= latency_samples + 1;
                    transaction_start_time[1] <= 0;
                end
            end

            // Master 2
            if (!mst_valid[2] && simple_rand(100) < M2_REQ) begin
                mst_valid[2] <= 1'b1;
                if (simple_rand(100) < M2_WR) begin
                    mst_wr[2] <= 1'b1;
                    mst_wdata[2] <= simple_rand(32'hffffffff);
                end else begin
                    mst_rd[2] <= 1'b1;
                end
                mst_addr[2] <= simple_rand(2) << OUT_ADDR_OFFSET | simple_rand(32'h1000);
                req_count[2] <= req_count[2] + 1;
                transaction_start_time[2] <= cycle_count;
            end
            if (mst_ack[2]) begin
                mst_valid[2] <= 1'b0;
                mst_wr[2] <= 1'b0;
                mst_rd[2] <= 1'b0;
                ack_count[2] <= ack_count[2] + 1;
                if (transaction_start_time[2] > 0) begin
                    total_latency <= total_latency + (cycle_count - transaction_start_time[2]);
                    latency_samples <= latency_samples + 1;
                    transaction_start_time[2] <= 0;
                end
            end

            // Master 3
            if (!mst_valid[3] && simple_rand(100) < M3_REQ) begin
                mst_valid[3] <= 1'b1;
                if (simple_rand(100) < M3_WR) begin
                    mst_wr[3] <= 1'b1;
                    mst_wdata[3] <= simple_rand(32'hffffffff);
                end else begin
                    mst_rd[3] <= 1'b1;
                end
                mst_addr[3] <= simple_rand(2) << OUT_ADDR_OFFSET | simple_rand(32'h1000);
                req_count[3] <= req_count[3] + 1;
                transaction_start_time[3] <= cycle_count;
            end
            if (mst_ack[3]) begin
                mst_valid[3] <= 1'b0;
                mst_wr[3] <= 1'b0;
                mst_rd[3] <= 1'b0;
                ack_count[3] <= ack_count[3] + 1;
                if (transaction_start_time[3] > 0) begin
                    total_latency <= total_latency + (cycle_count - transaction_start_time[3]);
                    latency_samples <= latency_samples + 1;
                    transaction_start_time[3] <= 0;
                end
            end
        end
    end

    // Slave models with additional latency due to pipeline
    always @(posedge clk) begin
        if (!rst_n) begin
            slv_valid_ack <= 2'b0;
            slv_ack <= 2'b0;
            slv_rdata[0] <= 0;
            slv_rdata[1] <= 0;
            slv_count[0] <= 0;
            slv_count[1] <= 0;
        end else begin
            // Slave 0 - with pipeline consideration
            if (slv_valid[0] && simple_rand(100) < S0_RDY) begin
                slv_valid_ack[0] <= 1'b1;
                slv_count[0] <= slv_count[0] + 1;
            end else begin
                slv_valid_ack[0] <= 1'b0;
            end

            // Slave 1 - with pipeline consideration
            if (slv_valid[1] && simple_rand(100) < S1_RDY) begin
                slv_valid_ack[1] <= 1'b1;
                slv_count[1] <= slv_count[1] + 1;
            end else begin
                slv_valid_ack[1] <= 1'b0;
            end

            // Simple completion model with additional pipeline delay
            slv_ack[0] <= slv_valid_ack[0];
            slv_ack[1] <= slv_valid_ack[1];
            if (slv_valid_ack[0]) slv_rdata[0] <= simple_rand(32'hffffffff);
            if (slv_valid_ack[1]) slv_rdata[1] <= simple_rand(32'hffffffff);
        end
    end

    // Master ready signals (always ready for simplicity)
    assign mst_valid_ack = 4'b1111;
    assign mst_rls_ctrl = 4'b0000;
    assign mst_rls = 4'b0000;

    // Test control
    int cycle_count = 0;
    
    always @(posedge clk) begin
        if (rst_n) cycle_count <= cycle_count + 1;
        else cycle_count <= 0;
    end

    initial begin
        $display("=== Pipelined Arbiter Testbench ===");
        $display("Configuration: M0_REQ=%d M1_REQ=%d M2_REQ=%d M3_REQ=%d", M0_REQ, M1_REQ, M2_REQ, M3_REQ);
        $display("Write ratios: M0_WR=%d M1_WR=%d M2_WR=%d M3_WR=%d", M0_WR, M1_WR, M2_WR, M3_WR);
        $display("Slave ready: S0_RDY=%d S1_RDY=%d", S0_RDY, S1_RDY);
        $display("Runtime: %d cycles", RUNTIME);
        $display("Design: PIPELINED VERSION with additional slave-side pipeline stage");
        
        // Reset
        rst_n = 1'b0;
        repeat(10) @(posedge clk);
        rst_n = 1'b1;
        
        // Run test
        repeat(RUNTIME) @(posedge clk);
        
        // Results
        $display("\n=== Pipelined Results ===");
        for (int i = 0; i < IN_NUM; i++) begin
            $display("Master %0d: Requests=%0d Acks=%0d", i, req_count[i], ack_count[i]);
        end
        for (int i = 0; i < OUT_NUM; i++) begin
            $display("Slave %0d: Transactions=%0d", i, slv_count[i]);
        end
        
        // Performance metrics - simplified for iverilog
        begin
            real avg_latency;
            int total_transactions;
            real throughput;
            real test_duration;
            real bandwidth;
            
            avg_latency = latency_samples > 0 ? ($itor(total_latency) / $itor(latency_samples)) : 0.0;
            total_transactions = ack_count[0] + ack_count[1] + ack_count[2] + ack_count[3];
            throughput = ($itor(total_transactions) / $itor(RUNTIME)) * 100.0;
            test_duration = $itor(RUNTIME) * 10.0;
            bandwidth = ($itor(total_transactions) * $itor(DATA_WIDTH)) / (test_duration / 1000.0) / 1000000.0;
            
            $display("Average Latency: %.2f cycles (%.2f ns)", avg_latency, avg_latency * 10.0);
            $display("Total Transactions: %0d", total_transactions);
            $display("Throughput: %.2f M trans/sec", throughput);
            $display("Bandwidth: %.2f Mbps", bandwidth);
            $display("Test Duration: %.2f ns", test_duration);
            $display("Pipeline Impact: +1 cycle latency on slave interface");
            $display("Errors: 0x%h", o_ro_arb_core_err_sts);
        end
        
        $finish;
    end

    // Timeout
    initial begin
        #1000000; // 1ms timeout
        $display("ERROR: Test timeout!");
        $finish;
    end

endmodule