module baseecc72_decoder (
    input  wire [71:0] codeword_i,
    output wire        base_accept_o,
    output wire        base_reject_o,
    output wire [63:0] candidate_payload_o,
    output wire [7:0]  syndrome_o,
    output wire [71:0] corrected_codeword_o
);

    reg [71:0] correction_mask_r;
    reg        trusted_correction_r;

    assign syndrome_o[7] = ^(codeword_i & 72'hffffffffffffffffff);
    assign syndrome_o[6] = ^(codeword_i & 72'h67980a9f46235cb50e);
    assign syndrome_o[5] = ^(codeword_i & 72'h6c911954f390723c2a);
    assign syndrome_o[4] = ^(codeword_i & 72'hea2cc551c893c2f150);
    assign syndrome_o[3] = ^(codeword_i & 72'h2fe52083091414a1c2);
    assign syndrome_o[2] = ^(codeword_i & 72'h9423494a123956ce00);
    assign syndrome_o[1] = ^(codeword_i & 72'hd57592635bafa90000);
    assign syndrome_o[0] = ^(codeword_i & 72'hfbdeffbca440000000);

    always @* begin
        correction_mask_r = 72'd0;
        trusted_correction_r = (syndrome_o == 8'h00);
        case (syndrome_o)
            8'h00: begin trusted_correction_r = 1'b1; correction_mask_r = 72'd0; end
`include "baseecc72_decode_table.vh"
            default: begin trusted_correction_r = 1'b0; correction_mask_r = 72'd0; end
        endcase
    end

    assign corrected_codeword_o = codeword_i ^ correction_mask_r;
    assign candidate_payload_o = corrected_codeword_o[63:0];
    assign base_accept_o = trusted_correction_r;
    assign base_reject_o = !trusted_correction_r;

endmodule
