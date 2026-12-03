module seal_certificate_guard #(
    parameter PAYLOAD_W = 64,
    parameter CERT_W    = 8
) (
    input  wire [PAYLOAD_W-1:0] candidate_payload_i,
    input  wire [CERT_W-1:0]    stored_cert_i,
    input  wire                 stored_cert_valid_i,
    input  wire                 base_accept_i,
    input  wire                 base_reject_i,
    input  wire                 result_valid_i,

    output wire [CERT_W-1:0]    recomputed_cert_o,
    output wire                 cert_match_raw_o,
    output wire                 cert_match_o,
    output wire                 cert_mismatch_o,
    output wire                 metadata_missing_o,
    output wire                 protocol_error_o,
    output wire                 final_accept_o,
    output wire                 final_reject_o
);

    wire [CERT_W-1:0] recomputed_cert_w;

    seal_certificate_recompute #(
        .CERT_W(CERT_W)
    ) u_cert_guard_param_gen (
        .payload_i(candidate_payload_i[63:0]),
        .cert_o(recomputed_cert_w)
    );

    assign recomputed_cert_o = recomputed_cert_w;
    assign cert_match_raw_o = (recomputed_cert_o == stored_cert_i);
    assign cert_match_o = stored_cert_valid_i && cert_match_raw_o;
    assign cert_mismatch_o = stored_cert_valid_i && !cert_match_raw_o;
    assign metadata_missing_o = result_valid_i && !stored_cert_valid_i;

    assign protocol_error_o = result_valid_i &&
        ((base_accept_i && base_reject_i) ||
         (!base_accept_i && !base_reject_i));

    assign final_accept_o =
        result_valid_i &&
        !protocol_error_o &&
        base_accept_i &&
        cert_match_o;

    assign final_reject_o =
        result_valid_i &&
        (protocol_error_o ||
         metadata_missing_o ||
         base_reject_i ||
         (base_accept_i && !cert_match_o));

endmodule
