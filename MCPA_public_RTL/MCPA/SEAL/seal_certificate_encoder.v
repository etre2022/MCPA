// Eight parity projections for the integrated SEAL certificate.
module seal_certificate_encoder (
    input  wire [63:0] payload_i,
    output wire [7:0]  cert_o
);

    assign cert_o[0] = ^(payload_i & 64'hc108095504a0d000);
    assign cert_o[1] = ^(payload_i & 64'ha240402825185022);
    assign cert_o[2] = ^(payload_i & 64'hd431244020010521);
    assign cert_o[3] = ^(payload_i & 64'h285051024020b502);
    assign cert_o[4] = ^(payload_i & 64'h244004248a2c0914);
    assign cert_o[5] = ^(payload_i & 64'ha001433202822490);
    assign cert_o[6] = ^(payload_i & 64'h12aa50200a02c804);
    assign cert_o[7] = ^(payload_i & 64'h86918a0884408210);

endmodule
