// Simple FIFO module for arbiter testbench
module simple_fifo #(
    parameter WIDTH = 32,
    parameter DEPTH = 8,
    parameter BW = $clog2(DEPTH)
) (
    input  logic clk,
    input  logic rst_n,
    
    output logic full,
    output logic empty,
    output logic [BW:0] cnt,
    
    input  logic wr,
    input  logic [WIDTH-1:0] wdat,
    
    input  logic rd,
    output logic [WIDTH-1:0] rdat,
    
    output logic [WIDTH-1:0] dbg_port
);

    logic [WIDTH-1:0] mem [DEPTH-1:0];
    logic [BW-1:0] wr_ptr, rd_ptr;
    logic [BW:0] count;
    
    assign cnt = count;
    assign full = (count == DEPTH);
    assign empty = (count == 0);
    assign dbg_port = rdat;
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= '0;
            rd_ptr <= '0;
            count <= '0;
        end else begin
            case ({wr & ~full, rd & ~empty})
                2'b10: begin // Write only
                    mem[wr_ptr] <= wdat;
                    wr_ptr <= wr_ptr + 1;
                    count <= count + 1;
                end
                2'b01: begin // Read only
                    rd_ptr <= rd_ptr + 1;
                    count <= count - 1;
                end
                2'b11: begin // Read and write
                    mem[wr_ptr] <= wdat;
                    wr_ptr <= wr_ptr + 1;
                    rd_ptr <= rd_ptr + 1;
                end
                default: ; // No operation
            endcase
        end
    end
    
    assign rdat = empty ? '0 : mem[rd_ptr];

endmodule