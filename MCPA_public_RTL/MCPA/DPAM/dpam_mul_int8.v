// Signed INT8 DPAM with exponent voting and detector-driven mantissa substitution.
module dpam_mul_int8 (
    input  signed [7:0] a,
    input  signed [7:0] b,
    output signed [15:0] p,
    output        pdf_detect
);
    localparam integer MANTISSA_WIDTH = 7;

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

    function [6:0] rem_extract7;
        input [7:0] x;
        input [2:0] pos;
        reg [5:0] frac;
        begin
            if (pos >= 3'd6) begin
                frac = (x >> (pos - 3'd6)) & 6'h3f;
                rem_extract7 = {frac, 1'b1};
            end else begin
                case (pos)
                    3'd5: rem_extract7 = {x[4:0], 2'b01};
                    3'd4: rem_extract7 = {x[3:0], 3'b001};
                    3'd3: rem_extract7 = {x[2:0], 4'b0001};
                    3'd2: rem_extract7 = {x[1:0], 5'b00001};
                    3'd1: rem_extract7 = {x[0], 6'b000001};
                    default: rem_extract7 = 7'b0000001;
                endcase
            end
        end
    endfunction

    function [15:0] mag_product_from_dpam;
        input [3:0] final_pos;
        input [6:0] rem_fraction;
        reg [7:0] product_mantissa;
        begin
            product_mantissa = {1'b1, rem_fraction};
            if (final_pos >= 4'd7)
                mag_product_from_dpam = ({8'b0, product_mantissa} << (final_pos - 4'd7));
            else
                mag_product_from_dpam = ({8'b0, product_mantissa} >> (4'd7 - final_pos));
        end
    endfunction

    wire [2:0] pos_a = lod_pos(mag_a);
    wire [2:0] pos_b = lod_pos(mag_b);
    wire [6:0] rem_a = rem_extract7(mag_a, pos_a);
    wire [6:0] rem_b = rem_extract7(mag_b, pos_b);

    wire [7:0] s_vec;
    wire [6:0] e_vec;
    dpam_vectors u_vectors(rem_a, rem_b, s_vec, e_vec);

    wire [7:0] corrected = s_vec + {1'b0, e_vec};
    wire [7:0] primary_sum = {corrected[7:4], s_vec[3:0]};
    wire [7:0] redundant_sum;
    wire [7:0] rem_sum;
    dpam_selector u_selector(primary_sum, redundant_sum, pdf_detect, rem_sum);
    dpam_redundant_mantissa u_redundant (
        .lhs(rem_a), .rhs(rem_b), .mantissa_sum(redundant_sum)
    );
    dpam_detector u_detector(e_vec[6:4], s_vec[7], pdf_detect);

    wire [3:0] exp_voted, atmr1, atmr2, atmr3;
    dpam_exp_paths u_exp(pos_a, pos_b, atmr1, atmr2, atmr3);
    dpam_voter u_voter(atmr1, atmr2, atmr3, exp_voted);
    wire [3:0] final_pos = (exp_voted + {3'b000, rem_sum[7]}) & 4'hf;
    wire [15:0] mag_p = mag_product_from_dpam(final_pos, rem_sum[6:0]);
    wire [15:0] signed_bits = (zero_a | zero_b) ? 16'h0000 : (sign_p ? ((~mag_p) + 16'd1) : mag_p);
    assign p = signed_bits;
endmodule

module dpam_redundant_mantissa (
    input [6:0] lhs,
    input [6:0] rhs,
    output [7:0] mantissa_sum
);
    wire [6:0] carry_pair = lhs & rhs;
    wire [6:0] difference = lhs ^ rhs;
    wire [7:0] approximate_sum = {
        carry_pair[6], difference[6:1] | carry_pair[5:0], difference[0]
    };
    wire [7:0] compensation = {
        1'b0, difference[6:1] & carry_pair[5:0], 1'b0
    };
    wire [7:0] corrected_sum = approximate_sum + compensation;
    assign mantissa_sum = {corrected_sum[7:4], approximate_sum[3:0]};
endmodule

module dpam_exp_paths(input [2:0] aa,bb, output reg [3:0] atmr1,atmr2,atmr3);
        reg a0, a1, a2, b0, b1, b2;
        reg s0, s1, e1, s2, e2, s3;
        reg p1_exact, c1, p2_exact, c2;
        reg atmr1_c2, atmr2_c2;
    always @* begin
            a0 = aa[0]; a1 = aa[1]; a2 = aa[2];
            b0 = bb[0]; b1 = bb[1]; b2 = bb[2];
            s0 = a0 ^ b0;
            s1 = (a1 ^ b1) | (a0 & b0);
            e1 = (a1 ^ b1) & a0 & b0;
            s2 = (a2 ^ b2) | (a1 & b1);
            e2 = (a2 ^ b2) & a1 & b1;
            s3 = a2 & b2;
            p1_exact = s1 ^ e1;
            c1 = e1;
            p2_exact = s2 ^ e2 ^ c1;
            c2 = e2 | (s2 & c1);
            atmr1_c2 = e2 | (s2 & e1);
            atmr2_c2 = e2 | (s2 & c1);
            atmr1 = {s3 | atmr1_c2, s2 ^ e2 ^ e1, s1, s0};
            atmr2 = {s3 | atmr2_c2, s2, p1_exact, s0};
            atmr3 = {s3, p2_exact, p1_exact, s0};
    end
endmodule

module dpam_voter(input [3:0] atmr1,atmr2,atmr3, output [3:0] result);
    assign result = (atmr1 & atmr2) | (atmr1 & atmr3) | (atmr2 & atmr3);
endmodule

module dpam_vectors(input [6:0] rem_a,rem_b, output [7:0] s_vec, output [6:0] e_vec);
    assign s_vec[0] = rem_a[0] ^ rem_b[0];
    assign e_vec[0] = 1'b0;
    assign e_vec[1] = (rem_a[1] ^ rem_b[1]) & rem_a[0] & rem_b[0];
    assign s_vec[1] = (rem_a[1] ^ rem_b[1]) | (rem_a[0] & rem_b[0]);
    assign e_vec[2] = (rem_a[2] ^ rem_b[2]) & rem_a[1] & rem_b[1];
    assign s_vec[2] = (rem_a[2] ^ rem_b[2]) | (rem_a[1] & rem_b[1]);
    assign e_vec[3] = (rem_a[3] ^ rem_b[3]) & rem_a[2] & rem_b[2];
    assign s_vec[3] = (rem_a[3] ^ rem_b[3]) | (rem_a[2] & rem_b[2]);
    assign e_vec[4] = (rem_a[4] ^ rem_b[4]) & rem_a[3] & rem_b[3];
    assign s_vec[4] = (rem_a[4] ^ rem_b[4]) | (rem_a[3] & rem_b[3]);
    assign e_vec[5] = (rem_a[5] ^ rem_b[5]) & rem_a[4] & rem_b[4];
    assign s_vec[5] = (rem_a[5] ^ rem_b[5]) | (rem_a[4] & rem_b[4]);
    assign e_vec[6] = (rem_a[6] ^ rem_b[6]) & rem_a[5] & rem_b[5];
    assign s_vec[6] = (rem_a[6] ^ rem_b[6]) | (rem_a[5] & rem_b[5]);
    assign s_vec[7] = rem_a[6] & rem_b[6];

endmodule

module dpam_detector(input [6:4] e_vec,input s7,output pdf_detect);
    assign pdf_detect = (e_vec[4] & e_vec[5]) | (e_vec[5] & e_vec[6]) | (e_vec[6] & s7);
endmodule
module dpam_selector(input [7:0] primary_sum,redundant_sum,input pdf_detect,output [7:0] rem_sum);
    assign rem_sum = pdf_detect ? redundant_sum : primary_sum;
endmodule
