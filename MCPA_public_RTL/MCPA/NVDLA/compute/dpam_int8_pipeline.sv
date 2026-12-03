// Six-stage signed INT8 DPAM lane with a registered detector and signed reconstruction.
module dpam_int8_pipeline (
    input clk,
    input reset_n,
    input valid_i,
    output valid_o,
    input  signed [7:0] a,
    input  signed [7:0] b,
    output signed [15:0] p,
    output        pdf_detect
);

    wire [7:0] a_bits = a[7:0];
    wire [7:0] b_bits = b[7:0];
    wire       sign_p = a_bits[7] ^ b_bits[7];
    wire [7:0] mag_a = a_bits[7] ? ((~a_bits) + 8'd1) : a_bits;
    wire [7:0] mag_b = b_bits[7] ? ((~b_bits) + 8'd1) : b_bits;
    wire       zero_a = (mag_a == 8'd0);
    wire       zero_b = (mag_b == 8'd0);

    function [2:0] lod_pos;
        input [7:0] x;
        begin
            if (x[7]) lod_pos = 3'd7;
            else if (x[6]) lod_pos = 3'd6;
            else if (x[5]) lod_pos = 3'd5;
            else if (x[4]) lod_pos = 3'd4;
            else if (x[3]) lod_pos = 3'd3;
            else if (x[2]) lod_pos = 3'd2;
            else if (x[1]) lod_pos = 3'd1;
            else lod_pos = 3'd0;
        end
    endfunction

    // Separate magnitude, LOD, and normalization. Only valid qualifies these data registers.
    function [6:0] normalized_fraction;
        input [7:0] magnitude;
        begin
            casez (magnitude)
                8'b1???????: normalized_fraction = {magnitude[6:1], 1'b1};
                8'b01??????: normalized_fraction = {magnitude[5:0], 1'b1};
                8'b001?????: normalized_fraction = {magnitude[4:0], 2'b01};
                8'b0001????: normalized_fraction = {magnitude[3:0], 3'b001};
                8'b00001???: normalized_fraction = {magnitude[2:0], 4'b0001};
                8'b000001??: normalized_fraction = {magnitude[1:0], 5'b00001};
                8'b0000001?: normalized_fraction = {magnitude[0], 6'b000001};
                default: normalized_fraction = 7'b0000001;
            endcase
        end
    endfunction

    reg [7:0] magnitude_a, magnitude_b;
    reg [6:0] rem_a, rem_b;
    reg [3:0] normalized_exp;
    reg [1:0] sign_front, zero_front;
    wire [3:0] atmr1, atmr2, atmr3, exponent_vote;
    dpam_exp_paths u_exp(lod_pos(magnitude_a), lod_pos(magnitude_b), atmr1, atmr2, atmr3);
    dpam_voter u_voter(atmr1, atmr2, atmr3, exponent_vote);
    always @(posedge clk) begin
        magnitude_a <= mag_a;
        magnitude_b <= mag_b;
        rem_a <= normalized_fraction(magnitude_a);
        rem_b <= normalized_fraction(magnitude_b);
        normalized_exp <= exponent_vote;
        sign_front <= {sign_front[0], sign_p};
        zero_front <= {zero_front[0], zero_a | zero_b};
    end

    wire [7:0] s_vec;
    wire [6:0] e_vec;
    dpam_vectors u_vectors(rem_a, rem_b, s_vec, e_vec);

    wire [7:0] corrected = s_vec + {1'b0, e_vec};
    wire [7:0] primary_sum = {corrected[7:4], s_vec[3:0]};
    wire [7:0] redundant_sum;

    dpam_redundant_mantissa u_redundant (
        .lhs(rem_a), .rhs(rem_b), .mantissa_sum(redundant_sum)
    );
    wire detect_now;
    dpam_detector u_detector(e_vec[6:4], s_vec[7], detect_now);

    reg [7:0] primary_stage, redundant_stage;
    reg [3:0] exponent_stage;
    reg zero_stage, sign_stage, detect_stage;
    always @(posedge clk) begin
        primary_stage <= primary_sum;
        redundant_stage <= redundant_sum;
        exponent_stage <= normalized_exp;
        zero_stage <= zero_front[1];
        sign_stage <= sign_front[1];
        detect_stage <= detect_now;
    end
    // Selection and shift remain on the same transaction as the checked mantissas.
    wire [7:0] rem_sum;
    dpam_selector u_selector(primary_stage, redundant_stage, detect_stage, rem_sum);
    wire [3:0] final_pos = (exponent_stage + {3'b000, rem_sum[7]}) & 4'hf;
    reg [2:0] detect_tail;
    wire [15:0] result;
    dpam_reconstruct reconstruct (
        .clk(clk), .fraction(rem_sum[6:0]), .position(final_pos),
        .subtract(sign_stage), .use_zero(zero_stage), .result(result)
    );
    reg [5:0] valid;
    always @(posedge clk) begin
        detect_tail <= {detect_tail[1:0], detect_stage};
        if (!reset_n) valid <= 0;
        else valid <= {valid[4:0], valid_i};
    end
    assign p = result;
    assign valid_o = valid[5];
    assign pdf_detect = detect_tail[2];
endmodule
