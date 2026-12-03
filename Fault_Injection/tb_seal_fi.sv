`timescale 1ns/1ps

// Directed examples from the SEAL deployment regression. Masks are XORed into
// the stored codeword and certificate independently before the read-side logic.
module tb_seal_fi;
    reg [63:0] payload;
    reg [71:0] code_mask;
    reg [7:0] cert_mask;
    wire [71:0] codeword;
    wire [63:0] candidate, safe_payload;
    wire [7:0] written_cert, recomputed_cert, syndrome;
    wire [7:0] stored_cert = written_cert ^ cert_mask;
    wire base_accept, base_reject, cert_match, cert_mismatch;
    wire final_accept, final_reject, safe_valid;
    integer cases = 0;

    baseecc72_encoder encoder(.payload_i(payload), .codeword_o(codeword));
    baseecc72_decoder decoder(
        .codeword_i(codeword ^ code_mask), .base_accept_o(base_accept),
        .base_reject_o(base_reject), .candidate_payload_o(candidate), .syndrome_o(syndrome)
    );
    seal_certificate_encoder writer(.payload_i(payload), .cert_o(written_cert));
    seal_read_lane guard(
        .candidate_payload_i(candidate), .stored_cert_i(stored_cert),
        .stored_cert_valid_i(1'b1), .base_accept_i(base_accept),
        .base_reject_i(base_reject), .result_valid_i(1'b1),
        .recomputed_cert_o(recomputed_cert), .cert_match_o(cert_match),
        .cert_mismatch_o(cert_mismatch), .final_accept_o(final_accept),
        .final_reject_o(final_reject), .safe_payload_o(safe_payload),
        .safe_payload_valid_o(safe_valid)
    );

    task automatic check_case(
        input string name,
        input [71:0] word_fault,
        input [7:0] cert_fault,
        input [63:0] expected_candidate,
        input [7:0] expected_syndrome, expected_stored, expected_recomputed,
        input bit expected_base_accept, expected_accept
    );
        bit expected_match;
        begin
            code_mask = word_fault;
            cert_mask = cert_fault;
            expected_match = expected_stored == expected_recomputed;
            #1;
            if (candidate !== expected_candidate || syndrome !== expected_syndrome ||
                {base_accept, base_reject} !== {expected_base_accept, !expected_base_accept})
                $fatal(1, "%s: candidate=%h syndrome=%h base_accept=%b base_reject=%b",
                       name, candidate, syndrome, base_accept, base_reject);
            if (stored_cert !== expected_stored || recomputed_cert !== expected_recomputed ||
                {cert_match, cert_mismatch} !== {expected_match, !expected_match})
                $fatal(1, "%s: stored=%h recomputed=%h match=%b mismatch=%b",
                       name, stored_cert, recomputed_cert, cert_match, cert_mismatch);
            if ({final_accept, final_reject, safe_valid} !==
                {expected_accept, !expected_accept, expected_accept} ||
                (expected_accept && safe_payload !== expected_candidate))
                $fatal(1, "%s: accept=%b reject=%b valid=%b payload=%h",
                       name, final_accept, final_reject, safe_valid, safe_payload);
            cases = cases + 1;
        end
    endtask

    initial begin
        // Each row specifies both fault masks, then the golden candidate,
        // syndrome, stored and recomputed certificates, and both accept flags.
        payload = 64'h1;
        check_case("clean", 72'h0, 8'h00, payload, 8'h00, 8'h04, 8'h04, 1, 1);

        payload = 64'h0123456789abcdef;
        check_case("two adjacent bits corrected", 72'h3, 8'h00,
                   payload, 8'h68, 8'ha7, 8'ha7, 1, 1);
        check_case("miscorrection rejected by certificate", 72'h5, 8'h00,
                   64'h0123456789abc1ea, 8'h40, 8'ha7, 8'h8f, 1, 0);
        check_case("stored certificate bit flipped", 72'h0, 8'h01,
                   payload, 8'h00, 8'ha6, 8'ha7, 1, 0);
        check_case("coincident faults match wrong candidate", 72'h5, 8'h28,
                   64'h0123456789abc1ea, 8'h40, 8'h8f, 8'h8f, 1, 1);
        check_case("native ECC rejects", 72'h10001, 8'h00,
                   64'h0123456789aacdee, 8'h02, 8'ha7, 8'ha7, 0, 0);
        $display("SEAL_FI_PASS cases=%0d", cases);
        $finish;
    end
endmodule
