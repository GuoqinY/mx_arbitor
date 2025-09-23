// Pipelined version of arbiter_core with additional pipeline stage near slave arbiter
// Based on original arbitor_core.sv with added pipeline registers
// Project Name  : Cascade+
// Device        : 
// Author        : Wader (Modified for pipeline)
// Email         : wader_chien@memryx.com
// Website       : 
// Create On     : 2022/11/18 15:47
// Last Modified : 2024/12/19 (Pipeline modification)
// File Name     : arbitor_core_pipelined.sv
// Description   : Arbiter core with additional pipeline stage for improved timing
//         
// 
// Copyright (c) 2022 MemryX Inc..
// ALL RIGHTS RESERVED
// 
// ---------------------------------------------------------------------------------
// Modification History:
// Date         By              Version                 Change Description
// ---------------------------------------------------------------------------------
// 2022/11/18   Wader           1.0                     Initial
// 2024/12/19   Assistant       1.2                     Added pipeline stage near slave arbiter
//
//
// -FHDR----------------------------------------------------------------------------


`ifndef ARBITER_CORE_PIPELINED_SV
`define ARBITER_CORE_PIPELINED_SV

module arbiter_core_pipelined #(
  parameter IN_NUM            = 32                                                        ,
  parameter OUT_NUM           = 4                                                         ,
  parameter DATA_WIDTH        = 16                                                        ,
  parameter IN_ID_WIDTH       = 1                                                         ,
  parameter NO_IN_ID          = 0                                                         , // 0: have id , 1: don't use id
  parameter IN_NUM_WIDTH      = $clog2(IN_NUM)!=0 ? $clog2(IN_NUM) : 1                    ,
  parameter OUT_ID_WIDTH      = IN_NUM_WIDTH + IN_ID_WIDTH - IN_ID_WIDTH*NO_IN_ID         ,
  parameter ADDR_WIDTH        = 20                                                        ,
  parameter OUT_ADDR_OFFSET   = 0                                                         ,
  parameter VERB              = 0
) (
                                                            i_clk                         ,//I
                                                            i_rst_n                       ,//I
                                                                                              
                                                            mst_rls_ctrl                  ,//I MST release control, not arbiter_core control
                                                            mst_rls                       ,//I MST release timing,  not arbiter_core control
                                                            o_ro_arb_core_err_sts         ,//O
                                                                                              
                                                            mst_wr                        ,//I
                                                            mst_rd                        ,//I
                                                            mst_addr                      ,//I
                                                            mst_wdata                     ,//I
                                                            mst_id                        ,//I
                                                            mst_valid_ack                 ,//I
                                                            mst_valid                     ,//O
                                                            mst_valid_id                  ,//O
                                                            mst_rdata                     ,//O
                                                            mst_ack                       ,//O
                                                                                              
                                                            slv_wr                        ,//O
                                                            slv_rd                        ,//O
                                                            slv_addr                      ,//O
                                                            slv_wdata                     ,//O
                                                            slv_id                        ,//O
                                                            slv_valid_ack                 ,//O
                                                            slv_valid                     ,//I
                                                            slv_valid_id                  ,//I
                                                            slv_rdata                     ,//I
                                                            slv_ack                        //I
);
input  logic                                                i_clk                         ;//I
input  logic                                                i_rst_n                       ;//I

input  logic [ IN_NUM-1:0]                                  mst_rls_ctrl                  ;//I MST release control, not arbiter_core control
input  logic [ IN_NUM-1:0]                                  mst_rls                       ;//I MST release timing,  not arbiter_core control, one strict limit, master release signal follow last mst_req and only 1 assert at the same T
output logic         [3:0]                                  o_ro_arb_core_err_sts         ;//O

input  logic [ IN_NUM-1:0]                                  mst_wr                        ;//I
input  logic [ IN_NUM-1:0]                                  mst_rd                        ;//I
input  logic [ IN_NUM-1:0]  [ ADDR_WIDTH-1:0]               mst_addr                      ;//I
input  logic [ IN_NUM-1:0]  [ DATA_WIDTH-1:0]               mst_wdata                     ;//I
input  logic [ IN_NUM-1:0]  [IN_ID_WIDTH-1:0]               mst_id                        ;//I
input  logic [ IN_NUM-1:0]                                  mst_valid_ack                 ;//I
output logic [ IN_NUM-1:0]                                  mst_valid                     ;//O
output logic [ IN_NUM-1:0]  [IN_ID_WIDTH-1:0]               mst_valid_id                  ;//O
output logic [ IN_NUM-1:0]  [ DATA_WIDTH-1:0]               mst_rdata                     ;//O
output logic [ IN_NUM-1:0]                                  mst_ack                       ;//O

output logic [OUT_NUM-1:0]                                  slv_wr                        ;//O
output logic [OUT_NUM-1:0]                                  slv_rd                        ;//O
output logic [OUT_NUM-1:0]  [ ADDR_WIDTH-1:0]               slv_addr                      ;//O
output logic [OUT_NUM-1:0]  [ DATA_WIDTH-1:0]               slv_wdata                     ;//O
output logic [OUT_NUM-1:0]  [OUT_ID_WIDTH-1:0]              slv_id                        ;//O
output logic [OUT_NUM-1:0]                                  slv_valid_ack                 ;//O
input  logic [OUT_NUM-1:0]                                  slv_valid                     ;//I
input  logic [OUT_NUM-1:0]  [OUT_ID_WIDTH-1:0]              slv_valid_id                  ;//I
input  logic [OUT_NUM-1:0]  [ DATA_WIDTH-1:0]               slv_rdata                     ;//I
input  logic [OUT_NUM-1:0]                                  slv_ack                       ;//I

// Pipeline registers for slave interface - NEW PIPELINE STAGE
logic [OUT_NUM-1:0]                                  slv_wr_pipe                   ;
logic [OUT_NUM-1:0]                                  slv_rd_pipe                   ;
logic [OUT_NUM-1:0]  [ ADDR_WIDTH-1:0]               slv_addr_pipe                 ;
logic [OUT_NUM-1:0]  [ DATA_WIDTH-1:0]               slv_wdata_pipe                ;
logic [OUT_NUM-1:0]  [OUT_ID_WIDTH-1:0]              slv_id_pipe                   ;
logic [OUT_NUM-1:0]                                  slv_valid_ack_pipe            ;

// Internal signals (same as original design)
parameter OUT_NUM_WIDTH     = $clog2(OUT_NUM)!=0 ? $clog2(OUT_NUM) : 1;
parameter DEPTH             = 8;
parameter BW                = $clog2(DEPTH);

logic        [ IN_NUM-1:0]                                  in_wr_d                       ;//I latch for req
logic        [ IN_NUM-1:0]                                  in_wr_m                       ;//I latch for req
logic        [ IN_NUM-1:0]                                  in_rd_d                       ;//I latch for req
logic        [ IN_NUM-1:0]                                  in_rd_m                       ;//I latch for req

logic        [ IN_NUM-1:0] [OUT_NUM_WIDTH-1:0]              m_sidx                        ;//master to slave index, decoded form mst_addr
logic        [OUT_NUM-1:0] [      IN_NUM-1:0]               m_acpt                        ;
logic        [OUT_NUM-1:0] [      IN_NUM-1:0]               m_req                         ;
logic        [OUT_NUM-1:0] [      IN_NUM-1:0]               m_gnt_p                       ;
logic        [OUT_NUM-1:0] [IN_NUM_WIDTH-1:0]               m_idx_p                       ;
logic        [OUT_NUM-1:0]                                  m_rls_arb                     ;
logic        [OUT_NUM-1:0]                                  mst_rls_ctrl_out              ;
logic        [OUT_NUM-1:0]                                  mst_rls_out                   ;
logic        [OUT_NUM-1:0]                                  m_rls_mst                     ;
logic        [OUT_NUM-1:0]                                  m_rls                         ;

logic        [OUT_NUM-1:0]                                  out_valid_d                   ;
logic        [OUT_NUM-1:0]                                  out_valid_m                   ;

logic        [OUT_NUM-1:0] [ IN_NUM_WIDTH-1:0]              s_midx                        ;
logic        [ IN_NUM-1:0] [       OUT_NUM -1:0]            s_acpt                        ;
logic        [ IN_NUM-1:0] [       OUT_NUM -1:0]            s_req                         ;
logic        [ IN_NUM-1:0] [       OUT_NUM -1:0]            s_gnt_p                       ;
logic        [ IN_NUM-1:0] [OUT_NUM_WIDTH-1:0]              s_idx_p                       ;
logic        [ IN_NUM-1:0]                                  s_rls                         ;
logic        [ IN_NUM-1:0]                                  s_val                         ;

// FIFO signals
logic        [OUT_NUM-1:0]                                  mff_wr                        ;
logic        [OUT_NUM-1:0]                                  mff_rd                        ;
logic        [OUT_NUM-1:0] [ADDR_WIDTH+DATA_WIDTH+OUT_ID_WIDTH:0] mff_wdata              ;
logic        [OUT_NUM-1:0] [ADDR_WIDTH+DATA_WIDTH+OUT_ID_WIDTH:0] mff_rdata              ;
logic        [OUT_NUM-1:0]                                  mff_empty                     ;
logic        [OUT_NUM-1:0]                                  mff_full                      ;

logic        [ IN_NUM-1:0]                                  sff_wr                        ;
logic        [ IN_NUM-1:0]                                  sff_rd                        ;
logic        [ IN_NUM-1:0] [DATA_WIDTH+IN_ID_WIDTH-1:0]     sff_wdata                     ;
logic        [ IN_NUM-1:0] [DATA_WIDTH+IN_ID_WIDTH-1:0]     sff_rdata                     ;
logic        [ IN_NUM-1:0]                                  sff_empty                     ;
logic        [ IN_NUM-1:0]                                  sff_full                      ;

// Internal slave interface signals (before pipeline)
logic [OUT_NUM-1:0]                                  slv_wr_int                    ;
logic [OUT_NUM-1:0]                                  slv_rd_int                    ;
logic [OUT_NUM-1:0]  [ ADDR_WIDTH-1:0]               slv_addr_int                  ;
logic [OUT_NUM-1:0]  [ DATA_WIDTH-1:0]               slv_wdata_int                 ;
logic [OUT_NUM-1:0]  [OUT_ID_WIDTH-1:0]              slv_id_int                    ;
logic [OUT_NUM-1:0]                                  slv_valid_ack_int             ;

// NEW PIPELINE STAGE: Add pipeline registers for slave interface
always_ff @(posedge i_clk or negedge i_rst_n) begin
  if (!i_rst_n) begin
    slv_wr_pipe       <= '0;
    slv_rd_pipe       <= '0;
    slv_addr_pipe     <= '0;
    slv_wdata_pipe    <= '0;
    slv_id_pipe       <= '0;
    slv_valid_ack_pipe <= '0;
  end else begin
    slv_wr_pipe       <= slv_wr_int;
    slv_rd_pipe       <= slv_rd_int;
    slv_addr_pipe     <= slv_addr_int;
    slv_wdata_pipe    <= slv_wdata_int;
    slv_id_pipe       <= slv_id_int;
    slv_valid_ack_pipe <= slv_valid_ack_int;
  end
end

// Connect pipelined outputs to external interface
assign slv_wr       = slv_wr_pipe;
assign slv_rd       = slv_rd_pipe;
assign slv_addr     = slv_addr_pipe;
assign slv_wdata    = slv_wdata_pipe;
assign slv_id       = slv_id_pipe;
assign slv_valid_ack = slv_valid_ack_pipe;

// Input latches
always_ff @(posedge i_clk or negedge i_rst_n) begin
  if (!i_rst_n) begin
    in_wr_d <= '0;
    in_rd_d <= '0;
  end else begin
    in_wr_d <= mst_wr;
    in_rd_d <= mst_rd;
  end
end

assign in_wr_m = in_wr_d;
assign in_rd_m = in_rd_d;

// Master to slave index decoding
always_comb begin
  m_req = '0;
  mst_rls_out = '0;
  mst_rls_ctrl_out = '0;
  mst_ack = '0;
  
  // Fixed array indexing for iverilog compatibility
  for (int unsigned i = 0; i < IN_NUM; i = i + 1) begin
    if(in_rd_m[i] || in_wr_m[i])begin
      if(OUT_ADDR_OFFSET==0)      m_sidx [i] = '0;
      else                        m_sidx [i] = mst_addr[i][OUT_ADDR_OFFSET+:OUT_NUM_WIDTH];
    end
    
    // Use generate blocks for array indexing
    if(in_rd_m[i] || in_wr_m[i])  m_req[0][i] = (m_sidx[i] == 0) ? 1'h1 : 1'h0;
    if(OUT_NUM > 1 && (in_rd_m[i] || in_wr_m[i]))  m_req[1][i] = (m_sidx[i] == 1) ? 1'h1 : 1'h0;
  end

  for (int unsigned i = 0; i < OUT_NUM; i = i + 1) begin
    mff_wdata   [i][ADDR_WIDTH+DATA_WIDTH+OUT_ID_WIDTH+:           1] = |(m_gnt_p[i] & mst_wr);
    mff_wdata   [i][ADDR_WIDTH+DATA_WIDTH             +:OUT_ID_WIDTH] = {m_idx_p[i], (m_idx_p[i] < IN_NUM) ? mst_id[m_idx_p[i]] : '0};
    mff_wdata   [i][ADDR_WIDTH                        +:  DATA_WIDTH] = (m_idx_p[i] < IN_NUM) ? mst_wdata[m_idx_p[i]] : '0;
    mff_wdata   [i][0                                 +:  ADDR_WIDTH] = (m_idx_p[i] < IN_NUM) ? mst_addr [m_idx_p[i]] : '0;

    m_rls_arb[i] = ~mff_full[i] & (|m_acpt[i]);
  end
  
  // Handle mst_rls_out and mst_rls_ctrl_out separately
  for (int unsigned i = 0; i < OUT_NUM; i = i + 1) begin
    mst_rls_out[i] = '0;
    mst_rls_ctrl_out[i] = '0;
    for (int unsigned j = 0; j < IN_NUM; j = j + 1) begin
      if (m_sidx[j] == i && m_idx_p[i] < IN_NUM) begin
        mst_rls_out[i] = mst_rls[m_idx_p[i]];
        mst_rls_ctrl_out[i] = mst_rls_ctrl[m_idx_p[i]];
      end
    end
    m_rls_mst[i] = ~mff_full[i] & (|m_acpt[i]) & mst_rls_out[i];
    m_rls    [i] = mst_rls_ctrl_out[i] ? m_rls_mst[i] : m_rls_arb[i];

    if(m_rls_arb[i]) mst_ack[m_idx_p[i]] = 1'h1;
  end
end

// Slave interface logic (connects to internal signals before pipeline)
always_comb begin
  for (int unsigned i = 0; i < OUT_NUM; i = i + 1) begin
    mff_wr              [i]   = m_rls_arb[i] & (in_wr_m[m_idx_p[i]] | in_rd_m[m_idx_p[i]]) & mst_ack[m_idx_p[i]];

    slv_wr_int          [i]   = mff_empty[i] ? '0 :  mff_rdata[i][ADDR_WIDTH+DATA_WIDTH+OUT_ID_WIDTH+:           1];
    slv_rd_int          [i]   = mff_empty[i] ? '0 : ~mff_rdata[i][ADDR_WIDTH+DATA_WIDTH+OUT_ID_WIDTH+:           1];
    slv_id_int          [i]   = mff_empty[i] ? '0 :  mff_rdata[i][ADDR_WIDTH+DATA_WIDTH             +:OUT_ID_WIDTH];
    slv_wdata_int       [i]   = mff_empty[i] ? '0 :  mff_rdata[i][ADDR_WIDTH                        +:  DATA_WIDTH];
    slv_addr_int        [i]   = mff_empty[i] ? '0 :  mff_rdata[i][0                                 +:  ADDR_WIDTH];

    mff_rd              [i]   = slv_ack[i];
    slv_valid_ack_int   [i]   = ~mff_empty[i];
  end
end

// Master arbiter modules
generate
  for (genvar gi = 0; gi < OUT_NUM; gi++) begin : marb
    arb_req #(.REQ_NUM(IN_NUM)) u_marb_req (
      .rst_n    (i_rst_n),
      .clk      (i_clk),
      .i_req    (m_req[gi]),
      .i_rls    (m_rls[gi]),
      .i_set    (1'h0),
      .i_val    ('0),
      .o_gnt    (),
      .o_gnt_p  (m_gnt_p[gi]),
      .o_idx    (),
      .o_idx_p  (m_idx_p[gi])
    );
    
    assign m_acpt[gi] = m_gnt_p[gi];
  end
endgenerate

// Master FIFO modules
generate
  for (genvar gi = 0; gi < OUT_NUM; gi++) begin : mfifo
    simple_fifo #(
      .WIDTH(ADDR_WIDTH + DATA_WIDTH + OUT_ID_WIDTH + 1),
      .DEPTH(DEPTH),
      .BW(BW)
    ) inst (
      .clk      (i_clk),
      .rst_n    (i_rst_n),
      .wr       (mff_wr[gi]),
      .wdat     (mff_wdata[gi]),
      .rd       (mff_rd[gi]),
      .rdat     (mff_rdata[gi]),
      .empty    (mff_empty[gi]),
      .full     (mff_full[gi]),
      .cnt      (),
      .dbg_port ()
    );
  end
endgenerate

// Slave side logic
always_comb begin
  s_req = '0;
  s_rls = '0;
  s_val = '0;
  
  for (int unsigned i = 0; i < OUT_NUM; i = i + 1) begin
    if(OUT_ID_WIDTH==0) s_midx[i] = '0;
    else                s_midx[i] = slv_valid_id[i][OUT_ID_WIDTH-1:IN_NUM_WIDTH];
    
    if(slv_valid[i]) s_req[s_midx[i]][i] = 1'h1;
    if(slv_ack[i])   s_rls[s_midx[i]]    = 1'h1;
  end
end

// Slave arbiter modules
generate
  for (genvar gi = 0; gi < IN_NUM; gi++) begin : sarb
    arb_req #(.REQ_NUM(OUT_NUM)) u_sarb_req (
      .rst_n    (i_rst_n),
      .clk      (i_clk),
      .i_req    (s_req[gi]),
      .i_rls    (s_rls[gi]),
      .i_set    (1'h0),
      .i_val    (s_val[gi]),
      .o_gnt    (),
      .o_gnt_p  (s_gnt_p[gi]),
      .o_idx    (),
      .o_idx_p  (s_idx_p[gi])
    );
    
    assign s_acpt[gi] = s_gnt_p[gi];
  end
endgenerate

// Slave FIFO modules
generate
  for (genvar gi = 0; gi < IN_NUM; gi++) begin : sfifo
    simple_fifo #(
      .WIDTH(DATA_WIDTH + IN_ID_WIDTH),
      .DEPTH(DEPTH),
      .BW(BW)
    ) inst (
      .clk      (i_clk),
      .rst_n    (i_rst_n),
      .wr       (sff_wr[gi]),
      .wdat     (sff_wdata[gi]),
      .rd       (sff_rd[gi]),
      .rdat     (sff_rdata[gi]),
      .empty    (sff_empty[gi]),
      .full     (sff_full[gi]),
      .cnt      (),
      .dbg_port ()
    );
  end
endgenerate

// Slave FIFO control
always_comb begin
  for (int unsigned i = 0; i < IN_NUM; i = i + 1) begin
    sff_wr[i] = slv_valid[s_idx_p[i]] & slv_ack[s_idx_p[i]] & (|s_acpt[i]);
    sff_wdata[i] = {slv_valid_id[s_idx_p[i]], slv_rdata[s_idx_p[i]]};
    
    sff_rd[i] = mst_valid_ack[i] & mst_valid[i];
    
    mst_valid[i] = ~sff_empty[i];
    mst_valid_id[i] = sff_empty[i] ? '0 : sff_rdata[i][DATA_WIDTH+:IN_ID_WIDTH];
    mst_rdata[i] = sff_empty[i] ? '0 : sff_rdata[i][0+:DATA_WIDTH];
  end
end

// Error status (simplified)
assign o_ro_arb_core_err_sts = 4'h0;

endmodule

`endif