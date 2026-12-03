// One parity group of the fixed-INT8 NVDLA CMAC result: 64 signed products.
// Per-level registered reduction leaves no combinational path between groups.
module cmac_dot_product_64 (
    input clk,
    input reset_n,
    input valid_i,
    input [511:0] a, b,
    output signed [21:0] y,
    output valid_o
);
    wire [63:0] product_valid;
    wire signed [21:0] node [0:6][0:63];
    reg [5:0] valid_tree;

    for (genvar lane=0;lane<64;lane=lane+1) begin : lanes
        wire signed [15:0] product;
        begin : protected_int8
            dpam_int8_pipeline u_lane (
                .clk(clk), .reset_n(reset_n), .valid_i(valid_i),
                .a(a[8*lane+:8]), .b(b[8*lane+:8]),
                .p(product), .valid_o(product_valid[lane]), .pdf_detect()
            );
        end
        assign node[0][lane] = product;
    end

    for (genvar level=0;level<6;level=level+1) begin : reduce
        localparam integer BITS=16+level;
        for (genvar group=0;group<(32>>level);group=group+1) begin : pair
            wire signed [BITS:0] left = $signed(node[level][2*group][BITS-1:0]);
            wire signed [BITS:0] right = $signed(node[level][2*group+1][BITS-1:0]);
            reg signed [BITS:0] sum;
            always @(posedge clk) sum <= left + right;
            assign node[level+1][group] = sum;
        end
    end

    // Every lane has identical valid latency and shares the same local acceptance.
    always @(posedge clk) begin
        if (!reset_n) valid_tree <= 0;
        else valid_tree <= {valid_tree[4:0],product_valid[0]};
    end
    reg signed [21:0] result;
    reg valid;
    always @(posedge clk) begin
        result <= node[6][0];
        valid <= reset_n && valid_tree[5];
    end
    assign y = result;
    assign valid_o = valid;
endmodule
