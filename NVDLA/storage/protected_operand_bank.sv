module protected_operand_bank (
    input wire clk, rd, input wire [10:0] raddr, input wire wr, input wire [10:0] waddr,
    input wire [1023:0] write_word, output wire [1023:0] read_word,
    output wire [10:0] reject_addr, input wire [71:0] flip, input wire [7:0] cert_flip,
    output wire [15:0] lane_accept, output wire lane_valid
);
    seal_cbuf mem(
        .clk(clk),.read_req(rd),.write_req(wr),.read_addr(raddr),.write_addr(waddr),.write_word(write_word),
        .c0_dout(read_word[511:0]),.c1_dout(read_word[1023:512]),
        .flip(flip),.cert_flip(cert_flip),.reload_local_addr_o(reject_addr),
        .lane_accept(lane_accept),.lane_valid(lane_valid));
endmodule
