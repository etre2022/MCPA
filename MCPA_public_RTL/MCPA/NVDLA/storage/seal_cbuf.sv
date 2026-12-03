module seal_cbuf (
    input wire [71:0] flip, input wire [7:0] cert_flip,
    input  wire          clk,
    input wire read_req, write_req,
    input wire [10:0] read_addr, write_addr,
    input wire [1023:0] write_word,
    output wire [511:0] c0_dout,c1_dout,
    output wire [10:0]   reload_local_addr_o,
    output wire [15:0] lane_accept,
    output wire lane_valid
);
    reg write_q;
    reg [10:0] write_addr_q;
    reg [1023:0] write_payload;
    reg rd_valid_q, raw_valid, decoded_valid;
    reg [10:0] rd_addr_q, raw_addr, decoded_addr;
    wire rd_issue_w = read_req && !write_q;
    always @(posedge clk) begin
        write_q <= write_req;
        if (write_req) begin
            write_addr_q <= write_addr;
            write_payload <= write_word;
        end
        rd_valid_q <= rd_issue_w;
        if (rd_issue_w) rd_addr_q <= read_addr;
        raw_valid <= rd_valid_q;
        if (rd_valid_q) raw_addr <= rd_addr_q;
        decoded_valid <= raw_valid;
        if (raw_valid) decoded_addr <= raw_addr;
    end
    wire [511:0] c0_wr_data_r = write_payload[511:0];
    wire [511:0] c1_wr_data_r = write_payload[1023:512];

    wire [511:0] c0_data_q_w;
    wire [511:0] c1_data_q_w;
    wire [127:0] c0_metadata_d_w;
    wire [127:0] c1_metadata_d_w;
    wire [127:0] c0_metadata_q_w;
    wire [127:0] c1_metadata_q_w;
    wire [7:0] c0_accept_w;
    wire [7:0] c1_accept_w;

    wire [10:0] c0_macro_addr_w = write_q ? write_addr_q : read_addr;
    wire [10:0] c1_macro_addr_w = write_q ? write_addr_q : read_addr;
    wire c0_macro_ce_w = write_q || rd_issue_w;
    wire c1_macro_ce_w = write_q || rd_issue_w;

    genvar slice_g;
    generate
        for (slice_g = 0; slice_g < 4; slice_g = slice_g + 1) begin : g_payload_macro
            cbuf_ram_2048x128 u_c0_payload_sram (
                .CLK(clk), .A(c0_macro_addr_w), .CE(c0_macro_ce_w), .WE(write_q),
                .Q(c0_data_q_w[(slice_g * 128) +: 128]),
                .D(c0_wr_data_r[(slice_g * 128) +: 128])
            );
            cbuf_ram_2048x128 u_c1_payload_sram (
                .CLK(clk), .A(c1_macro_addr_w), .CE(c1_macro_ce_w), .WE(write_q),
                .Q(c1_data_q_w[(slice_g * 128) +: 128]),
                .D(c1_wr_data_r[(slice_g * 128) +: 128])
            );
        end
    endgenerate

    genvar word_g;
    generate
        for (word_g = 0; word_g < 8; word_g = word_g + 1) begin : g_seal_lane
            wire [7:0] c0_write_ecc_w;
            wire [7:0] c1_write_ecc_w;
            wire [7:0] c0_write_c8_w;
            wire [7:0] c1_write_c8_w;
            wire [63:0] c0_candidate_w;
            wire [63:0] c1_candidate_w;
            wire c0_base_accept_w;
            wire c1_base_accept_w;
            wire c0_base_reject_w;
            wire c1_base_reject_w;
            wire [63:0] c0_safe_payload_w;
            wire [63:0] c1_safe_payload_w;

            baseecc72_encoder u_c0_encoder (
                .payload_i(c0_wr_data_r[(word_g * 64) +: 64]),
                .check_o(c0_write_ecc_w), .codeword_o()
            );
            baseecc72_encoder u_c1_encoder (
                .payload_i(c1_wr_data_r[(word_g * 64) +: 64]),
                .check_o(c1_write_ecc_w), .codeword_o()
            );
            seal_certificate_encoder u_c0_c8_generator (
                .payload_i(c0_wr_data_r[(word_g * 64) +: 64]), .cert_o(c0_write_c8_w)
            );
            seal_certificate_encoder u_c1_c8_generator (
                .payload_i(c1_wr_data_r[(word_g * 64) +: 64]), .cert_o(c1_write_c8_w)
            );
            assign c0_metadata_d_w[(word_g * 16) +: 16] = {c0_write_ecc_w, c0_write_c8_w};
            assign c1_metadata_d_w[(word_g * 16) +: 16] = {c1_write_ecc_w, c1_write_c8_w};

            reg [71:0] c0_raw_codeword;
            reg [7:0] c0_raw_cert;
            always @(posedge clk) begin
                c0_raw_codeword <= ({c0_metadata_q_w[(word_g * 16) + 8 +: 8], c0_data_q_w[(word_g * 64) +: 64]}) ^ (word_g == 0 ? flip : 72'b0);
                c0_raw_cert <= c0_metadata_q_w[(word_g * 16) +: 8] ^ (word_g == 0 ? cert_flip : 8'b0);
            end
            baseecc72_decoder u_c0_decoder (
                .codeword_i(c0_raw_codeword),
                .base_accept_o(c0_base_accept_w), .base_reject_o(c0_base_reject_w),
                .candidate_payload_o(c0_candidate_w), .syndrome_o(),
                .corrected_codeword_o()
            );
            reg [71:0] c1_raw_codeword;
            reg [7:0] c1_raw_cert;
            always @(posedge clk) begin
                c1_raw_codeword <= {c1_metadata_q_w[(word_g * 16) + 8 +: 8], c1_data_q_w[(word_g * 64) +: 64]};
                c1_raw_cert <= c1_metadata_q_w[(word_g * 16) +: 8];
            end
            baseecc72_decoder u_c1_decoder (
                .codeword_i(c1_raw_codeword),
                .base_accept_o(c1_base_accept_w), .base_reject_o(c1_base_reject_w),
                .candidate_payload_o(c1_candidate_w), .syndrome_o(),
                .corrected_codeword_o()
            );

            // Carry the ECC candidate, stored certificate and disposition together.
            reg [63:0] c0_decoded_payload;
            reg [7:0] c0_decoded_cert;
            reg c0_decoded_accept, c0_decoded_reject;
            always @(posedge clk) begin
                c0_decoded_payload <= c0_candidate_w;
                c0_decoded_cert <= c0_raw_cert;
                c0_decoded_accept <= c0_base_accept_w;
                c0_decoded_reject <= c0_base_reject_w;
            end
            seal_read_lane u_c0_seal_adapter (
                .candidate_payload_i(c0_decoded_payload),
                .stored_cert_i(c0_decoded_cert),
                .stored_cert_valid_i(decoded_valid),
                .base_accept_i(decoded_valid && c0_decoded_accept),
                .base_reject_i(decoded_valid && c0_decoded_reject),
                .result_valid_i(decoded_valid),
                .safe_payload_o(c0_safe_payload_w), .safe_payload_valid_o(),
                .recomputed_cert_o(), .cert_match_o(), .cert_mismatch_o(),
                .metadata_missing_o(), .protocol_error_o(),
                .final_accept_o(c0_accept_w[word_g]), .final_reject_o()
            );
            // Carry the ECC candidate, stored certificate and disposition together.
            reg [63:0] c1_decoded_payload;
            reg [7:0] c1_decoded_cert;
            reg c1_decoded_accept, c1_decoded_reject;
            always @(posedge clk) begin
                c1_decoded_payload <= c1_candidate_w;
                c1_decoded_cert <= c1_raw_cert;
                c1_decoded_accept <= c1_base_accept_w;
                c1_decoded_reject <= c1_base_reject_w;
            end
            seal_read_lane u_c1_seal_adapter (
                .candidate_payload_i(c1_decoded_payload),
                .stored_cert_i(c1_decoded_cert),
                .stored_cert_valid_i(decoded_valid),
                .base_accept_i(decoded_valid && c1_decoded_accept),
                .base_reject_i(decoded_valid && c1_decoded_reject),
                .result_valid_i(decoded_valid),
                .safe_payload_o(c1_safe_payload_w), .safe_payload_valid_o(),
                .recomputed_cert_o(), .cert_match_o(), .cert_mismatch_o(),
                .metadata_missing_o(), .protocol_error_o(),
                .final_accept_o(c1_accept_w[word_g]), .final_reject_o()
            );
            assign c0_dout[(word_g * 64) +: 64] =
                c0_accept_w[word_g] ? c0_safe_payload_w : 64'd0;
            assign c1_dout[(word_g * 64) +: 64] =
                c1_accept_w[word_g] ? c1_safe_payload_w : 64'd0;
        end
    endgenerate

    cbuf_ram_2048x128 u_c0_metadata_sram (
        .CLK(clk), .A(c0_macro_addr_w), .CE(c0_macro_ce_w), .WE(write_q),
        .Q(c0_metadata_q_w), .D(c0_metadata_d_w)
    );
    cbuf_ram_2048x128 u_c1_metadata_sram (
        .CLK(clk), .A(c1_macro_addr_w), .CE(c1_macro_ce_w), .WE(write_q),
        .Q(c1_metadata_q_w), .D(c1_metadata_d_w)
    );

    assign lane_accept = {c1_accept_w, c0_accept_w};
    assign lane_valid = decoded_valid;
    assign reload_local_addr_o = decoded_addr;
endmodule
