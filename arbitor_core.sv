// +FHDR----------------------------------------------------------------------------
// Project Name  : Cascade+
// Device        : 
// Author        : Wader
// Email         : wader_chien@memryx.com
// Website       : 
// Create On     : 2022/11/18 15:47
// Last Modified : 2022/11/18 15:47
// File Name     : /projects/cascade/cln12ffcll_a0/work/wchien/cascade_plus/design/mpu/arb/core/rtl/arbiter_core.sv
// Description   :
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
// 2011/11/18   Wader           1.1                     Add one improtant assumption that every SRAM master definitly receive the back channel
//                                                      read  = read data     valid
//                                                      write = back response valid
//
//
// -FHDR----------------------------------------------------------------------------


`ifndef ARBITER_CORE_SV
`define ARBITER_CORE_SV

module arbiter_core #(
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
output logic [OUT_NUM-1:0] [  ADDR_WIDTH-1:0]               slv_addr                      ;//O
output logic [OUT_NUM-1:0] [  DATA_WIDTH-1:0]               slv_wdata                     ;//O
output logic [OUT_NUM-1:0] [OUT_ID_WIDTH-1:0]               slv_id                        ;//O
output logic [OUT_NUM-1:0]                                  slv_valid_ack                 ;//O
input  logic [OUT_NUM-1:0]                                  slv_valid                     ;//I
input  logic [OUT_NUM-1:0] [OUT_ID_WIDTH-1:0]               slv_valid_id                  ;//I
input  logic [OUT_NUM-1:0] [  DATA_WIDTH-1:0]               slv_rdata                     ;//I
input  logic [OUT_NUM-1:0]                                  slv_ack                       ;//I

                              //register / wire
localparam int OUT_NUM_WIDTH  =  $clog2(OUT_NUM) != 0 ? $clog2(OUT_NUM) : 1;
localparam     DEPTH          =  3;//min : 3
localparam     BW             =  $clog2(DEPTH);

localparam     IN_PIPE        =  0;//Downstream / Upstream input loose 1T for timing check


logic        [ IN_NUM-1:0]                                  in_wr_d                       ;//I latch for req
logic        [ IN_NUM-1:0]                                  in_rd_d                       ;//I latch for req
logic        [ IN_NUM-1:0]                                  in_wr_m                       ;//I latch for req
logic        [ IN_NUM-1:0]                                  in_rd_m                       ;//I latch for req


logic        [ IN_NUM-1:0] [OUT_NUM_WIDTH-1:0]              m_sidx                        ;//master to slave index, decoded form mst_addr
logic        [OUT_NUM-1:0] [      IN_NUM-1:0]               m_acpt                        ;
logic        [OUT_NUM-1:0] [      IN_NUM-1:0]               m_req                         ;
logic        [OUT_NUM-1:0] [      IN_NUM-1:0]               m_gnt_p                       ;
logic        [OUT_NUM-1:0] [IN_NUM_WIDTH-1:0]               m_idx_p                       ;
logic        [OUT_NUM-1:0]                                  m_rls_arb                     ;//master arbiter can switch status, controled by arbiter
logic        [OUT_NUM-1:0]                                  mst_rls_ctrl_out              ;//master arbiter can switch status, controled by master, trans to specified arbiter
logic        [OUT_NUM-1:0]                                  mst_rls_out                   ;//master arbiter can switch status, controled by master, trans to specified arbiter
logic        [OUT_NUM-1:0]                                  m_rls_mst                     ;//master arbiter can switch status, controled by master, need to consider fifo and gnt
logic        [OUT_NUM-1:0]                                  m_rls                         ;//master arbiter release = mst_rls_ctrl ? m_rls_mst : m_rls_arb

logic        [OUT_NUM-1:0]                                  out_valid_d                   ;//I latch for req
logic        [OUT_NUM-1:0]                                  out_valid_m                   ;//I latch for req

logic        [OUT_NUM-1:0] [ IN_NUM_WIDTH-1:0]              s_midx                        ;//slave to master index, truncated from slv_valid_id
logic        [ IN_NUM-1:0] [       OUT_NUM -1:0]            s_acpt                        ;
logic        [ IN_NUM-1:0] [       OUT_NUM -1:0]            s_req                         ;
logic        [ IN_NUM-1:0] [       OUT_NUM -1:0]            s_gnt_p                       ;
logic        [ IN_NUM-1:0] [ OUT_NUM_WIDTH -1:0]            s_idx_p                       ;
logic        [ IN_NUM-1:0]                                  s_rls                         ;

logic        [ IN_NUM-1:0] [7:0]                            m_ocnt                        ;//debug master outstanding count

                              //Master FIFO
logic        [OUT_NUM-1:0] [ADDR_WIDTH+DATA_WIDTH+OUT_ID_WIDTH+1-1:0]  mff_wdata          ;//{RW, IDX, ID, DATA, ADDR}
logic        [OUT_NUM-1:0] [ADDR_WIDTH+DATA_WIDTH+OUT_ID_WIDTH+1-1:0]  mff_rdata          ;
logic        [OUT_NUM-1:0]                                             mff_full           ;
logic        [OUT_NUM-1:0]                                             mff_empty          ;
logic        [OUT_NUM-1:0]                                             mff_wr             ;
logic        [OUT_NUM-1:0]                                             mff_rd             ;

                              //Slave FIFO
logic        [ IN_NUM-1:0]               [DATA_WIDTH+IN_ID_WIDTH-1:0]  sff_wdata          ;//{RW, IDX, ID, DATA, ADDR}
logic        [ IN_NUM-1:0]               [DATA_WIDTH+IN_ID_WIDTH-1:0]  sff_rdata          ;
logic        [ IN_NUM-1:0]                                             sff_full           ;
logic        [ IN_NUM-1:0]                                             sff_empty          ;
logic        [ IN_NUM-1:0]                                             sff_wr             ;
logic        [ IN_NUM-1:0]                                             sff_rd             ;


                              //Assignment
                              //Downstrem
assign  m_acpt                =  m_req & m_gnt_p;

assign  in_rd_m               =  in_rd_d;
assign  in_wr_m               =  in_wr_d;



always@* begin
    m_sidx          =  '0;
    m_req           =  '0;
    mst_rls_ctrl_out=  '0;
    mst_rls_out     =  '0;
    m_rls_mst       =  '0;
    m_rls_arb       =  '0;
    m_rls           =  '0;

    mst_ack         =  '0;

  for (int unsigned i = 0; i < IN_NUM; i = i + 1) begin
    if(in_rd_m[i] || in_wr_m[i])begin//Take care of the only 1 Slave case
      if(OUT_ADDR_OFFSET==0)      m_sidx [i]            =  '0;
      else                        m_sidx [i]            =  mst_addr[i][OUT_ADDR_OFFSET+:OUT_NUM_WIDTH];
    end
//  mst_rls_out      [m_sidx[i]] = mst_rls_out      [m_sidx[i]] | mst_rls[i];//mst_rls only 1 assert at the same T, not mult driving
    mst_rls_out      [m_sidx[i]] = mst_rls     [m_idx_p[m_sidx[i]]];//mst_rls only 1 assert at the same T, not mult driving
    mst_rls_ctrl_out [m_sidx[i]] = mst_rls_ctrl[m_idx_p[m_sidx[i]]];//mst_rls only 1 assert at the same T, not mult driving

    if(in_rd_m[i] || in_wr_m[i])  m_req  [m_sidx[i]][i] =  1'h1;
  end

  for (int unsigned i = 0; i < OUT_NUM; i = i + 1) begin
    mff_wdata   [i][ADDR_WIDTH+DATA_WIDTH+OUT_ID_WIDTH+:           1]          =  |(m_gnt_p[i] & mst_wr);
    mff_wdata   [i][ADDR_WIDTH+DATA_WIDTH             +:OUT_ID_WIDTH]          =  {m_idx_p[i], mst_id[m_idx_p[i]]};
    mff_wdata   [i][ADDR_WIDTH                        +:  DATA_WIDTH]          =  mst_wdata[m_idx_p[i]];
    mff_wdata   [i][0                                 +:  ADDR_WIDTH]          =  mst_addr [m_idx_p[i]];

    m_rls_arb[i] =  ~mff_full[i] & (|m_acpt[i]) & (mst_rd[m_idx_p[m_sidx[i]]] | mst_wr[m_idx_p[m_sidx[i]]]);
    m_rls_mst[i] =  ~mff_full[i] & (|m_acpt[i]) & mst_rls_out[i];
    m_rls    [i] =  mst_rls_ctrl_out[i] ? m_rls_mst[i] : m_rls_arb[i];

    if(m_rls_arb[i]) mst_ack[m_idx_p[i]] =  1'h1;
  end
end

always_comb begin

  for (int unsigned i = 0; i < OUT_NUM; i = i + 1) begin

    mff_wr              [i]   =  m_rls_arb[i] & (in_wr_m[m_idx_p[i]] | in_rd_m[m_idx_p[i]]) & mst_ack[m_idx_p[i]];

    slv_wr              [i]   =  mff_empty[i] ? '0 :  mff_rdata[i][ADDR_WIDTH+DATA_WIDTH+OUT_ID_WIDTH+:           1];
    slv_rd              [i]   =  mff_empty[i] ? '0 : ~mff_rdata[i][ADDR_WIDTH+DATA_WIDTH+OUT_ID_WIDTH+:           1];
    slv_id              [i]   =  mff_empty[i] ? '0 :  mff_rdata[i][ADDR_WIDTH+DATA_WIDTH              +:OUT_ID_WIDTH];
    slv_wdata           [i]   =  mff_empty[i] ? '0 :  mff_rdata[i][ADDR_WIDTH                         +:  DATA_WIDTH];
    slv_addr            [i]   =  mff_empty[i] ? '0 :  mff_rdata[i][0                                  +:  ADDR_WIDTH];
    mff_rd              [i]   =  mff_empty[i] ? '0 : (slv_wr[i] | slv_rd[i]) & slv_ack[i];

  end
end


                              //Upstrem
assign  s_acpt                =  (s_req & s_gnt_p);
assign  out_valid_m           =  IN_PIPE ? out_valid_d : slv_valid;

always_comb begin
  s_midx            =  '0;
  s_req             =  '0;
  slv_valid_ack     =  '1;//IMPORTANT ASSUMPTIOIN : pipe doesn't full beasuse SRAM master is always take transaction, so slv_valid_ack tie 1

  for (int unsigned i = 0; i < IN_NUM; i = i + 1) begin
    sff_wdata [i][DATA_WIDTH+:IN_ID_WIDTH]        =  slv_valid_id[s_idx_p[i]][0+:IN_ID_WIDTH];
    sff_wdata [i][         0+: DATA_WIDTH]        =  slv_rdata   [s_idx_p[i]];

    s_rls[i] =  ~sff_full[i] & (|s_acpt[i]);
    
    //if(s_rls[i]) slv_valid_ack[s_idx_p[i]] = 1'h1;
    
  end 

  for (int unsigned i = 0; i < OUT_NUM; i = i + 1) begin
    if(out_valid_m[i])       s_midx            [i]  =  slv_valid_id[i][IN_ID_WIDTH+:IN_NUM_WIDTH];
    if(out_valid_m[i])       s_req  [s_midx[i]][i]  =  1'h1;
  end
end

always_comb begin
  for (int unsigned i = 0; i < IN_NUM; i = i + 1) begin
     sff_wr        [i]        =  s_rls[i] & (out_valid_m[s_idx_p[i]] & slv_valid_ack[s_idx_p[i]]);
    
     mst_valid    [i]         = ~sff_empty[i];
     mst_valid_id [i]         =  sff_empty[i] ? '0 : sff_rdata [i][DATA_WIDTH+:IN_ID_WIDTH];
     mst_rdata    [i]         =  sff_empty[i] ? '0 : sff_rdata [i][         0+: DATA_WIDTH];
     sff_rd        [i]        =  sff_empty[i] ? '0 : (mst_valid[i] & mst_valid_ack[i]);
    
  end
end



                              //Sequential
always_ff @(posedge i_clk or negedge i_rst_n) begin
  if(~i_rst_n)begin
    m_ocnt                    <=  '0;

    in_rd_d                   <=  '0;
    in_wr_d                   <=  '0;


    out_valid_d               <=  '0;
  end
  else begin
    for(int unsigned i=0; i< IN_NUM; i=i+1)begin
      m_ocnt[i] <= m_ocnt[i] + (8)'((mst_wr[i] | mst_rd[i]) & mst_ack[i]) - (8)'(mst_valid[i] & mst_valid_ack[i]);

      if     (in_rd_d[i] & ~mst_rls_ctrl[i] & mst_ack[i])  in_rd_d [i] <= 1'h0;
      else if(in_rd_d[i] &  mst_rls_ctrl[i] & mst_rls[i])  in_rd_d [i] <= 1'h0;
      else if(mst_rd[i]              )                     in_rd_d [i] <= 1'h1;

      if     (in_wr_d[i] & ~mst_rls_ctrl[i] & mst_ack[i])  in_wr_d [i] <= 1'h0;
      else if(in_wr_d[i] &  mst_rls_ctrl[i] & mst_rls[i])  in_wr_d [i] <= 1'h0;
      else if(mst_wr[i]              )                     in_wr_d [i] <= 1'h1;

    end

    for(int unsigned i=0; i< OUT_NUM; i=i+1)begin
      if     (out_valid_d[i] & slv_valid_ack[i]) out_valid_d [i] <=  1'h0;
      else if(slv_valid[i]                     ) out_valid_d [i] <=  1'h1;

    end
  end
end


                              //Master arbiter module

logic        [OUT_NUM-1:0] [       IN_NUM_WIDTH-1:0]              m_val                         ;
logic        [ IN_NUM-1:0] [      OUT_NUM_WIDTH-1:0]              s_val                         ;

assign  m_val = '0;
assign  s_val = '0;

arb_req
#(
                              .REQ_NUM                      (IN_NUM                       )
)
u_marb_req [OUT_NUM-1:0](
                              .rst_n                        (i_rst_n                      ),// I
                              .clk                          (i_clk                        ),// I
                              .i_req                        (m_req                        ),// I request, need to keep when request not finish until even done
                              .i_rls                        (m_rls                        ),// I release, switch to next gnt
                              .i_set                        (1'h0                         ),// I set    , set value base to switch to previous grant when multiple arbitration share arbiter
                              .i_val                        (m_val                        ),// I resote previous grant base, valid if i_set is high

                              .o_gnt                        (                             ),// O grant
                              .o_gnt_p                      (m_gnt_p                      ),// O grant
                              .o_idx                        (                             ),// O grant
                              .o_idx_p                      (m_idx_p                      ) // O grant

);

                              //Master grant FIFO
// Seems like Vivado has trouble with array instance with 2D port (dbg_port), so changing this to generate
generate
  for (genvar gi = 0; gi < OUT_NUM; gi++) begin : mfifo
    simple_fifo #(.WIDTH                 ( ADDR_WIDTH + DATA_WIDTH + OUT_ID_WIDTH+1),//{RW, ID, DATA, ADDR}
                  .DEPTH                 ( DEPTH                                   ),
                  .BW                    ( BW                                      )
    ) inst (
                              .clk                         (i_clk                        ),//I
                              .rst_n                       (i_rst_n                      ),//I

                              .full                        (mff_full [gi]                ),//O
                              .empty                       (mff_empty[gi]                ),//O

                              .wr                          (mff_wr   [gi]                ),//I
                              .wdat                        (mff_wdata[gi]                ),//I
                              .cnt                         (                             ),//I

                              .rd                          (mff_rd   [gi]                ),//I
                              .rdat                        (mff_rdata[gi]                ),//O
                              .dbg_port                    (                             ) //O
    );
  end : mfifo
endgenerate
                              //Slave arbiter module

arb_req
#(
                              .REQ_NUM                      (OUT_NUM                      )
)
u_sarb_req [IN_NUM-1:0](
                              .rst_n                        (i_rst_n                      ),// I
                              .clk                          (i_clk                        ),// I
                              .i_req                        (s_req                        ),// I request, need to keep when request not finish until even done
                              .i_rls                        (s_rls                        ),// I release, switch to next gnt
                              .i_set                        (1'h0                         ),// I set    , set value base to switch to previous grant when multiple arbitration share arbiter
                              .i_val                        (s_val                        ),// I resote previous grant base, valid if i_set is high

                              .o_gnt                        (                             ),// O grant
                              .o_gnt_p                      (s_gnt_p                      ),// O grant
                              .o_idx                        (                             ),// O grant
                              .o_idx_p                      (s_idx_p                      ) // O grant

);
                              
                              //Slave FIFO
// Seems like Vivado has trouble with array instance with 2D port (dbg_port), so changing this to generate
generate
  for (genvar gi = 0; gi < IN_NUM; gi++) begin : sfifo
    simple_fifo #(.WIDTH          ( DATA_WIDTH + IN_ID_WIDTH    ),//{ID, DATA}
                  .DEPTH          ( DEPTH                       ),
                  .BW             ( BW                          )
    ) inst (
                              .clk                         (i_clk                        ),//I
                              .rst_n                       (i_rst_n                      ),//I

                              .full                        (sff_full [gi]                ),//O
                              .empty                       (sff_empty[gi]                ),//O
                              .cnt                         (                             ),//O

                              .wr                          (sff_wr   [gi]                ),//I
                              .wdat                        (sff_wdata[gi]                ),//I

                              .rd                          (sff_rd   [gi]                ),//I
                              .rdat                        (sff_rdata[gi]                ),//O
                              .dbg_port                    (                             ) //O
    );
  end : sfifo
endgenerate

always_comb begin
  o_ro_arb_core_err_sts = 4'h0;

  for (int i=0; i<OUT_NUM; i++)begin
    if(mff_full [i] & mff_wr[i])  o_ro_arb_core_err_sts[0] =  o_ro_arb_core_err_sts[0] | 1'h1;
    if(mff_empty[i] & mff_rd[i])  o_ro_arb_core_err_sts[1] =  o_ro_arb_core_err_sts[1] | 1'h1;
  end

  for (int i=0; i<IN_NUM; i++)begin
    if(sff_full [i] & sff_wr[i])  o_ro_arb_core_err_sts[2] =  o_ro_arb_core_err_sts[2] | 1'h1;
    if(sff_empty[i] & sff_rd[i])  o_ro_arb_core_err_sts[3] =  o_ro_arb_core_err_sts[3] | 1'h1;
  end

end


endmodule

`endif // ARBITER_CORE_SV

