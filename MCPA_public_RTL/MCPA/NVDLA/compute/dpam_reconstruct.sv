// Reconstruct the selected INT8 product in three registered stages.
module dpam_reconstruct (
    input wire clk,
    input wire [6:0] fraction,
    input wire [3:0] position,
    input wire subtract,
    input wire use_zero,
    output reg [15:0] result
);
    reg [7:0] mantissa;
    reg [3:0] shift;
    reg sign_in, sign_out;
    reg [22:0] scaled;

    always @(posedge clk) begin
        mantissa <= use_zero ? 8'd0 : {1'b1, fraction};
        shift <= position;
        sign_in <= subtract;

        scaled <= {15'b0, mantissa} << shift;
        sign_out <= sign_in;

        // Truncate the unsigned magnitude before applying the product sign.
        result <= sign_out ? -scaled[22:7] : scaled[22:7];
    end
endmodule
