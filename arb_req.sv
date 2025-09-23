// Round-robin arbiter module for arbiter testbench
module arb_req #(
    parameter REQ_NUM = 4,
    parameter REQ_WIDTH = $clog2(REQ_NUM) != 0 ? $clog2(REQ_NUM) : 1
) (
    input  logic rst_n,
    input  logic clk,
    input  logic [REQ_NUM-1:0] i_req,
    input  logic i_rls,
    input  logic i_set,
    input  logic [REQ_WIDTH-1:0] i_val,
    
    output logic [REQ_NUM-1:0] o_gnt,
    output logic [REQ_NUM-1:0] o_gnt_p,
    output logic [REQ_WIDTH-1:0] o_idx,
    output logic [REQ_WIDTH-1:0] o_idx_p
);

    logic [REQ_WIDTH-1:0] grant_ptr;
    logic [REQ_NUM-1:0] grant_mask;
    logic [REQ_NUM-1:0] masked_req;
    logic [REQ_NUM-1:0] unmasked_req;
    logic [REQ_NUM-1:0] grant_sel;
    
    // Generate mask based on current grant pointer
    always_comb begin
        grant_mask = '0;
        for (int i = 0; i < REQ_NUM; i++) begin
            if (i > grant_ptr) grant_mask[i] = 1'b1;
        end
    end
    
    assign masked_req = i_req & grant_mask;
    assign unmasked_req = i_req;
    
    // Priority encoder for masked requests
    always_comb begin
        grant_sel = '0;
        if (|masked_req) begin
            // Grant to first requester after current pointer
            if (masked_req[0]) grant_sel[0] = 1'b1;
            else if (masked_req[1] && REQ_NUM > 1) grant_sel[1] = 1'b1;
            else if (masked_req[2] && REQ_NUM > 2) grant_sel[2] = 1'b1;
            else if (masked_req[3] && REQ_NUM > 3) grant_sel[3] = 1'b1;
            else if (masked_req[4] && REQ_NUM > 4) grant_sel[4] = 1'b1;
            else if (masked_req[5] && REQ_NUM > 5) grant_sel[5] = 1'b1;
            else if (masked_req[6] && REQ_NUM > 6) grant_sel[6] = 1'b1;
            else if (masked_req[7] && REQ_NUM > 7) grant_sel[7] = 1'b1;
        end else if (|unmasked_req) begin
            // Wrap around - grant to first requester from beginning
            if (unmasked_req[0]) grant_sel[0] = 1'b1;
            else if (unmasked_req[1] && REQ_NUM > 1) grant_sel[1] = 1'b1;
            else if (unmasked_req[2] && REQ_NUM > 2) grant_sel[2] = 1'b1;
            else if (unmasked_req[3] && REQ_NUM > 3) grant_sel[3] = 1'b1;
            else if (unmasked_req[4] && REQ_NUM > 4) grant_sel[4] = 1'b1;
            else if (unmasked_req[5] && REQ_NUM > 5) grant_sel[5] = 1'b1;
            else if (unmasked_req[6] && REQ_NUM > 6) grant_sel[6] = 1'b1;
            else if (unmasked_req[7] && REQ_NUM > 7) grant_sel[7] = 1'b1;
        end
    end
    
    // Convert one-hot to binary
    always_comb begin
        o_idx = '0;
        o_idx_p = '0;
        for (int i = 0; i < REQ_NUM; i++) begin
            if (grant_sel[i]) begin
                o_idx = i[REQ_WIDTH-1:0];
                o_idx_p = i[REQ_WIDTH-1:0];
            end
        end
    end
    
    assign o_gnt = grant_sel;
    assign o_gnt_p = grant_sel;
    
    // Update grant pointer on release
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            grant_ptr <= '0;
        end else if (i_set) begin
            grant_ptr <= i_val;
        end else if (i_rls && |grant_sel) begin
            grant_ptr <= o_idx_p;
        end
    end

endmodule