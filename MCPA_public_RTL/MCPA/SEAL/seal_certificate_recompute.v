module seal_certificate_recompute #(
    parameter CERT_W = 8
) (
    input  wire [63:0]       payload_i,
    output wire [CERT_W-1:0] cert_o
);

    function cert_parity;
        input [63:0] payload;
        input [63:0] mask;
        begin
            cert_parity = ^(payload & mask);
        end
    endfunction

    generate
        if (CERT_W >= 1) begin : g_cert_row_0
            assign cert_o[0] = cert_parity(payload_i, 64'hc108095504a0d000);
        end
        if (CERT_W >= 2) begin : g_cert_row_1
            assign cert_o[1] = cert_parity(payload_i, 64'ha240402825185022);
        end
        if (CERT_W >= 3) begin : g_cert_row_2
            assign cert_o[2] = cert_parity(payload_i, 64'hd431244020010521);
        end
        if (CERT_W >= 4) begin : g_cert_row_3
            assign cert_o[3] = cert_parity(payload_i, 64'h285051024020b502);
        end
        if (CERT_W >= 5) begin : g_cert_row_4
            assign cert_o[4] = cert_parity(payload_i, 64'h244004248a2c0914);
        end
        if (CERT_W >= 6) begin : g_cert_row_5
            assign cert_o[5] = cert_parity(payload_i, 64'ha001433202822490);
        end
        if (CERT_W >= 7) begin : g_cert_row_6
            assign cert_o[6] = cert_parity(payload_i, 64'h12aa50200a02c804);
        end
        if (CERT_W >= 8) begin : g_cert_row_7
            assign cert_o[7] = cert_parity(payload_i, 64'h86918a0884408210);
        end
`ifndef SYNTHESIS
        if (CERT_W < 1 || CERT_W > 8) begin : unsupported_width
            initial $fatal(1, "The supported certificate width is 1 through 8");
        end
`endif
    endgenerate

endmodule
