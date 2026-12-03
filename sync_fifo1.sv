module sync_fifo1 #(
    parameter int DATA_WIDTH = 8,
    parameter int DEPTH  = 16
)
(
    input clk ,
    input reset,

    input wr_en ,
    input rd_en,
    input [DATA_WIDTH-1:0] wdata,

    output logic [DATA_WIDTH-1:0] rdata,
    output logic empty,
    output logic full
);

localparam int ADDR_WIDTH = $clog2(DEPTH);

initial begin
    if (DEPTH < 2||(DEPTH & (DEPTH-1))!= 0)
        $fatal(1, "sync_fifo:DEPTH (%0d) must be a power of 2 and >= 2", DEPTH);
end

logic [ADDR_WIDTH:0] wr_ptr, rd_ptr;       
logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];          

assign empty = (wr_ptr==rd_ptr);
assign full=((wr_ptr[ADDR_WIDTH] !=rd_ptr[ADDR_WIDTH]) && wr_ptr[ADDR_WIDTH-1:0]==rd_ptr[ADDR_WIDTH-1:0]);

always_ff @(posedge clk) begin
    if (reset) begin
        wr_ptr <= '0;
        rd_ptr <= '0;
        rdata  <= '0;
    end
    else begin
        if (wr_en && (!full || (rd_en && !empty))) begin
            mem[wr_ptr[ADDR_WIDTH-1:0]] <= wdata;
            wr_ptr <= wr_ptr + 1'b1;
        end
        if (rd_en && !empty) begin
            rdata  <= mem[rd_ptr[ADDR_WIDTH-1:0]];
            rd_ptr <= rd_ptr + 1'b1;
        end
    end
end
endmodule



	