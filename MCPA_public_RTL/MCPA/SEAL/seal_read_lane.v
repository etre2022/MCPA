module seal_read_lane #(
    parameter PAYLOAD_W = 64,
    parameter CERT_W    = 8
) (
    input  wire [PAYLOAD_W-1:0] candidate_payload_i,
    input  wire [CERT_W-1:0]    stored_cert_i,
    input  wire                 stored_cert_valid_i,
    input  wire                 base_accept_i,
    input  wire                 base_reject_i,
    input  wire                 result_valid_i,

    output wire [PAYLOAD_W-1:0] safe_payload_o,
    output wire                 safe_payload_valid_o,
    output wire [CERT_W-1:0]    recomputed_cert_o,
    output wire                 cert_match_o,
    output wire                 cert_mismatch_o,
    output wire                 metadata_missing_o,
    output wire                 protocol_error_o,
    output wire                 final_accept_o,
    output wire                 final_reject_o
);

    seal_certificate_guard #(
        .PAYLOAD_W(PAYLOAD_W),
        .CERT_W(CERT_W)
    ) u_cert_guard_k8_check (
        .candidate_payload_i(candidate_payload_i),
        .stored_cert_i(stored_cert_i),
        .stored_cert_valid_i(stored_cert_valid_i),
        .base_accept_i(base_accept_i),
        .base_reject_i(base_reject_i),
        .result_valid_i(result_valid_i),
        .recomputed_cert_o(recomputed_cert_o),
        .cert_match_raw_o(),
        .cert_match_o(cert_match_o),
        .cert_mismatch_o(cert_mismatch_o),
        .metadata_missing_o(metadata_missing_o),
        .protocol_error_o(protocol_error_o),
        .final_accept_o(final_accept_o),
        .final_reject_o(final_reject_o)
    );

    assign safe_payload_o = candidate_payload_i;
    assign safe_payload_valid_o = final_accept_o;

endmodule
