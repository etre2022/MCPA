module baseecc72_encoder (
    input  wire [63:0] payload_i,
    output wire [7:0]  check_o,
    output wire [71:0] codeword_o
);

    // Parity equations derived from the BaseECC72 reference model.
    assign check_o[0] = ^(payload_i & 64'h4e4d5cf6fbbda1c2);
    assign check_o[1] = ^(payload_i & 64'h22e2feb3129953e8);
    assign check_o[2] = ^(payload_i & 64'h2100435bbfffffff);
    assign check_o[3] = ^(payload_i & 64'h65bc69f05a0a7b0e);
    assign check_o[4] = ^(payload_i & 64'hbc77b19a287f5092);
    assign check_o[5] = ^(payload_i & 64'hcd330be718c5d719);
    assign check_o[6] = ^(payload_i & 64'h189675bf6d426fc2);
    assign check_o[7] = ^(payload_i & 64'hbe3eb8d3aed6616d);
    assign codeword_o = {check_o, payload_i};

endmodule
