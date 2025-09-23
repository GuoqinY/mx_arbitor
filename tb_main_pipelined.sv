// Testbench for arbiter_core
`timescale 1ns/1ps

module arb_tb;

    // --------- Parameters (from your scaffold) ---------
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

    // --------- Clock/reset ---------
    logic clk;
    logic rst_n;

    initial begin
        clk = 0;
        forever #5 clk = ~clk; // 100 MHz
    end

    task automatic reset_dut(int cycles = 10);
        rst_n = 0;
        repeat (cycles) @(posedge clk);
        rst_n = 1;
        @(posedge clk);
    endtask

    // --------- DUT I/O ---------
    // Masters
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

    // Slaves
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

    // Error status
    logic [3:0]                        o_ro_arb_core_err_sts;

    // --------- DUT (PIPELINED VERSION) ---------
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

    // --------- Config knobs (defaults + plusarg overrides) ---------
    int unsigned SEED;
    int unsigned M_REQ_PCT   [IN_NUM];   // chance a master starts a request on a cycle (0..100)
    int unsigned M_WRITE_PCT [IN_NUM];   // chance that a new request is write (else read)
    int unsigned M_GAP_MIN   [IN_NUM];   // min idle cycles between requests
    int unsigned M_GAP_MAX   [IN_NUM];   // max idle cycles between requests

    int unsigned S_READY_PCT [OUT_NUM];  // chance slave accepts (valid_ack) when slv_valid asserted
    int unsigned S_RESP_MIN  [OUT_NUM];  // min cycles to completion (slv_ack)
    int unsigned S_RESP_MAX  [OUT_NUM];  // max cycles to completion (slv_ack)

    // global runtime
    int unsigned RUNTIME_CYCLES = 20000;

    // --------- State/scoreboard ---------
    typedef struct packed {
        bit            is_write;
        logic [ADDR_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] wdata;
        logic [OUT_ID_WIDTH-1:0] out_id; // as seen at slave side
        int            src_m;            // originating master
    } tx_t;

    // Per-slave incoming-accepted queue (accepted == valid_ack observed)
    tx_t accepted_q   [OUT_NUM][$];

    // Counters
    int unsigned mst_req_cnt   [IN_NUM];
    int unsigned mst_cpl_cnt   [IN_NUM]; // completions seen via mst_ack
    int unsigned slv_seen_cnt  [OUT_NUM]; // slv_valid seen
    int unsigned slv_acc_cnt   [OUT_NUM]; // valid_ack given
    int unsigned slv_cpl_cnt   [OUT_NUM]; // slv_ack pulsed

    // --------- Helpers ---------
    function automatic bit coin(int unsigned pct);
        // return 1 with probability pct%
        if (pct == 0) return 0;
        if (pct >= 100) return 1;
        return ($urandom_range(0,99) < pct);
    endfunction

    function automatic int urand_range_i(int lo, int hi);
        if (hi <= lo) return lo;
        return $urandom_range(lo, hi);
    endfunction

    // Centralized acceptance of a slave request: decide when to drive slv_valid_ack[j]
    task automatic maybe_ack_slave(input int j);
        if (slv_valid[j] && !slv_valid_ack[j]) begin
            if (coin(S_READY_PCT[j])) begin
                slv_valid_ack[j] <= 1'b1; // single-cycle accept by default
            end
        end else begin
            slv_valid_ack[j] <= 1'b0;
        end
    endtask

    // Centralized completion emission from slave after acceptance
    task automatic schedule_slave_completion(input int j, input tx_t tx);
        // random completion latency
        int delay_cyc = urand_range_i(S_RESP_MIN[j], S_RESP_MAX[j]);
        fork
            begin : do_cpl
                repeat (delay_cyc) @(posedge clk);
                slv_rdata[j] <= (tx.is_write) ? '0 : (tx.wdata ^ 32'hCAFE_BABE); // example
                slv_ack[j]   <= 1'b1;
                slv_cpl_cnt[j]++;
                @(posedge clk);
                slv_ack[j]   <= 1'b0;
            end
        join_none
    endtask

    // --------- Master agent processes ---------
    task automatic master_agent(input int i);
        int idle = 0;
        forever begin
            @(posedge clk);
            if (!rst_n) begin
                mst_valid[i]     <= 0;
                mst_wr[i]        <= 0;
                mst_rd[i]        <= 0;
                mst_addr[i]      <= '0;
                mst_wdata[i]     <= '0;
                mst_id[i]        <= IN_ID_WIDTH'(i);
                mst_valid_id[i]  <= IN_ID_WIDTH'(i);
                idle             = 10;  // Use blocking assignment for automatic variables
                // hold request until accepted
                if (mst_valid[i] && !mst_valid_ack[i]) begin
                    // keep driving same payload
                end
                else if (mst_valid[i] && mst_valid_ack[i]) begin
                    // request accepted, drop valid next cycle
                    mst_valid[i] <= 1'b0;
                    mst_wr[i]    <= 1'b0;
                    mst_rd[i]    <= 1'b0;
                end
                else begin
                    // idle path between requests
                    if (idle > 0) idle--;
                    else if (coin(M_REQ_PCT[i])) begin
                        bit is_wr = coin(M_WRITE_PCT[i]);
                        mst_valid[i]    <= 1'b1;
                        mst_wr[i]       <= is_wr;
                        mst_rd[i]       <= !is_wr;
                        mst_addr[i]     <= {$urandom, $urandom} & ((1<<ADDR_WIDTH)-1);
                        mst_wdata[i]    <= $urandom;
                        mst_id[i]       <= IN_ID_WIDTH'(i);
                        mst_valid_id[i] <= IN_ID_WIDTH'(i);
                        mst_req_cnt[i]++;
                        // random gap before we consider launching another request
                        idle            = urand_range_i(M_GAP_MIN[i], M_GAP_MAX[i]); // Use blocking assignment
                    end
                end

                // Optionally exercise rls signals (kept simple here)
                mst_rls_ctrl[i] <= 1'b0;
                mst_rls[i]      <= 1'b0;

                // Completion accounting
                if (mst_ack[i]) begin
                    mst_cpl_cnt[i]++;
                end
            end
        end
    endtask

    // --------- Slave monitor/driver processes ---------
    task automatic slave_agent(input int j);
        slv_valid_ack[j] <= 1'b0;
        slv_rdata[j]     <= '0;
        slv_ack[j]       <= 1'b0;

        forever begin
            @(posedge clk);
            if (!rst_n) begin
                slv_valid_ack[j] <= 1'b0;
                slv_rdata[j]     <= '0;
                slv_ack[j]       <= 1'b0;
                // accepted_q[j].delete(); // Not supported in iverilog
                // Observe requests presented by DUT
                if (slv_valid[j]) begin
                    slv_seen_cnt[j]++;
                end

                // Back-pressure / accept control
                maybe_ack_slave(j);

                // On acceptance, capture the transaction and schedule completion
                if (slv_valid[j] && slv_valid_ack[j]) begin
                    tx_t tx;
                    tx.is_write = slv_wr[j];
                    tx.addr     = slv_addr[j];
                    tx.wdata    = slv_wdata[j];
                    tx.out_id   = slv_valid_id[j];
                    tx.src_m    = slv_valid_id[j][IN_ID_WIDTH-1:0]; // assume low bits tag master
                    // accepted_q[j].push_back(tx); // Not supported in iverilog
                    slv_acc_cnt[j]++;
                    schedule_slave_completion(j, tx);
                end
            end
        end
    endtask

    // --------- Testbench control ---------
    task automatic apply_defaults_and_plusargs;
        // Defaults
        SEED = 32'h1234_ABCD;
        if ($value$plusargs("SEED=%d", SEED)) begin end
        $urandom(SEED);

        for (int i = 0; i < IN_NUM; i++) begin
            M_REQ_PCT[i]   = 20;  // 20% chance per eligible cycle
            M_WRITE_PCT[i] = 50;  // 50/50 R/W
            M_GAP_MIN[i]   = 1;
            M_GAP_MAX[i]   = 15;

            // Per-master plusargs e.g. +M0_REQ=75 +M1_WR=80 +M2_GAP=3,20
            // Simplified for iverilog compatibility
            case (i)
                0: begin
                    if ($value$plusargs("M0_REQ=%d", M_REQ_PCT[i])) begin end
                    if ($value$plusargs("M0_WR=%d", M_WRITE_PCT[i])) begin end
                end
                1: begin
                    if ($value$plusargs("M1_REQ=%d", M_REQ_PCT[i])) begin end
                    if ($value$plusargs("M1_WR=%d", M_WRITE_PCT[i])) begin end
                end
                2: begin
                    if ($value$plusargs("M2_REQ=%d", M_REQ_PCT[i])) begin end
                    if ($value$plusargs("M2_WR=%d", M_WRITE_PCT[i])) begin end
                end
                3: begin
                    if ($value$plusargs("M3_REQ=%d", M_REQ_PCT[i])) begin end
                    if ($value$plusargs("M3_WR=%d", M_WRITE_PCT[i])) begin end
                end
            endcase
        end

        for (int j = 0; j < OUT_NUM; j++) begin
            S_READY_PCT[j] = 60;  // 60% chance to accept on any cycle
            S_RESP_MIN[j]  = 2;
            S_RESP_MAX[j]  = 20;

            // Simplified for iverilog compatibility
            case (j)
                0: begin
                    if ($value$plusargs("S0_RDY=%d", S_READY_PCT[j])) begin end
                end
                1: begin
                    if ($value$plusargs("S1_RDY=%d", S_READY_PCT[j])) begin end
                end
            endcase
        end

        if ($value$plusargs("RUNTIME=%d", RUNTIME_CYCLES)) begin end
    endtask

    // Drive static defaults
    initial begin
        // zero all driven inputs
        mst_valid     = '0;
        mst_wr        = '0;
        mst_rd        = '0;
        foreach (mst_addr[i])  mst_addr[i]  = '0;
        foreach (mst_wdata[i]) mst_wdata[i] = '0;
        foreach (mst_id[i])    mst_id[i]    = '0;
        foreach (mst_valid_id[i]) mst_valid_id[i] = '0;

        slv_valid_ack = '0;
        foreach (slv_rdata[i]) slv_rdata[i] = '0;
        slv_ack       = '0;

        mst_rls_ctrl  = '0;
        mst_rls       = '0;

        // Configure & reset
        apply_defaults_and_plusargs();
        reset_dut();

        // Spawn agents
        for (int i=0; i<IN_NUM; i++) fork
            master_agent(i);
        join_none

        for (int j=0; j<OUT_NUM; j++) fork
            slave_agent(j);
        join_none

        // Run, then wrap up
        repeat (RUNTIME_CYCLES) @(posedge clk);
        $display("[TB] Time limit reached. Checking counts...");
        summarize();
        $finish;
    end

    // --------- Summary / basic checks ---------
    task automatic summarize;
        int total_req = 0, total_cpl = 0, total_slv_seen = 0, total_slv_acc = 0, total_slv_cpl = 0;
        for (int i=0;i<IN_NUM;i++) begin
            total_req += mst_req_cnt[i];
            total_cpl += mst_cpl_cnt[i];
            $display("  Master %0d: req=%0d cpl=%0d", i, mst_req_cnt[i], mst_cpl_cnt[i]);
        end
        for (int j=0;j<OUT_NUM;j++) begin
            total_slv_seen += slv_seen_cnt[j];
            total_slv_acc  += slv_acc_cnt[j];
            total_slv_cpl  += slv_cpl_cnt[j];
            $display("  Slave  %0d: seen=%0d acc=%0d cpl=%0d", j, slv_seen_cnt[j], slv_acc_cnt[j], slv_cpl_cnt[j]);
        end
        $display("Totals: req=%0d  mst_cpl=%0d  slv_seen=%0d  slv_acc=%0d  slv_cpl=%0d  errs=0x%0h",
                 total_req, total_cpl, total_slv_seen, total_slv_acc, total_slv_cpl, o_ro_arb_core_err_sts);

        // Soft sanity: every accepted slave op should ultimately complete
        if (total_slv_cpl < total_slv_acc)
            $warning("Some accepted slave ops did not complete: acc=%0d cpl=%0d", total_slv_acc, total_slv_cpl);

        // If your DUT guarantees completion for every accepted req, you could assert equality here.
        // assert(total_slv_cpl == total_slv_acc)
        //   else $error("Mismatch accepted vs completed at slaves");

        // Masters should see completions (for reads) — this depends on your protocol semantics.
        // You can strengthen/adjust the check once the exact behavior is confirmed.
    endtask

endmodule
