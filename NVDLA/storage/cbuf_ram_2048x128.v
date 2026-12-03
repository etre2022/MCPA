module cbuf_ram_2048x128 (
    input  wire         CLK,
    input  wire [10:0]  A,
    input  wire         CE,
    input  wire         WE,
    output wire [127:0] Q,
    input  wire [127:0] D
);

    sync_ram_1rw #(.WIDTH(128)) u_memory (.clk(CLK), .addr(A), .ce(CE), .write_en(WE), .data_in(D), .data_out(Q));
endmodule
