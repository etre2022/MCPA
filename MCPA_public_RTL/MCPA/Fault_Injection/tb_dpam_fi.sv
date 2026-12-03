`timescale 1ns/1ps
module tb_dpam_fi;
    reg signed [7:0] a, b;
    wire signed [15:0] product;
    wire detect;

    dpam_mul_int8 dut (.a(a), .b(b), .p(product), .pdf_detect(detect));

    task check_substitution(
        input signed [7:0] left, right,
        input [6:0] forced_e,
        input [7:0] golden_mantissa,
        input signed [15:0] golden_product
    );
        begin
            a = left;
            b = right;
            #1;
            if (detect !== 1'b0 || dut.primary_sum !== golden_mantissa ||
                dut.redundant_sum !== golden_mantissa || dut.rem_sum !== dut.primary_sum ||
                product !== golden_product)
                $fatal(1, "Clean DPAM mismatch for a=%0d b=%0d", a, b);

            // Transiently override the seven-bit primary correction vector.
            force dut.e_vec = forced_e;
            #1;
            if (detect !== 1'b1 || (^dut.primary_sum === 1'bx) ||
                dut.primary_sum === golden_mantissa || dut.redundant_sum !== golden_mantissa ||
                dut.rem_sum !== dut.redundant_sum || product !== golden_product)
                $fatal(1, "DPAM substitution mismatch for a=%0d b=%0d e=%h", a, b, forced_e);

            release dut.e_vec;
            #1;
            if (detect !== 1'b0 || dut.rem_sum !== dut.primary_sum || product !== golden_product)
                $fatal(1, "DPAM release mismatch for a=%0d b=%0d", a, b);
        end
    endtask

    initial begin
        // Each expected product is the clean DPAM result for these signed operands.
        check_substitution( 7, 7, 7'h30, 8'hc2,  16'sd48);
        check_substitution( 5, 5, 7'h60, 8'h42,  16'sd24);
        check_substitution(-7, 7, 7'h70, 8'hc2, -16'sd48);
        $display("DPAM_FI_PASS substitutions=3");
        $finish;
    end
endmodule
