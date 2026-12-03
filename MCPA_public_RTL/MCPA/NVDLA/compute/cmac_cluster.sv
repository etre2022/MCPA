// Four independent two-parity CMAC groups, 512 fixed-INT8 MAC lanes.
// The interface is a registered-boundary contract with the storage/recovery consumer.
module cmac_cluster (
    input clk,
    input reset_n,
    input [1023:0] activation,
    input [1023:0] weight,
    input [1:0] weight_slot,
    input weight_valid,
    input issue,
    output reg [175:0] results,
    output reg done
);
    reg [1023:0] activation_local;
    reg [1023:0] weight_stage;
    reg issue_local;
    wire [3:0] valid_even, valid_odd;
    wire [175:0] group_results;

    always @(posedge clk) begin
        activation_local <= activation;
        weight_stage <= weight;
        issue_local <= reset_n && issue;
        done <= reset_n && (&valid_even) && (&valid_odd);
        if (reset_n && (&valid_even) && (&valid_odd)) results <= group_results;
    end

    for (genvar group=0;group<4;group=group+1) begin : cmac
        wire [1023:0] local_weights;
        wire [511:0] a_even,a_odd,b_even,b_odd;
        for (genvar stripe=0;stripe<8;stripe=stripe+1) begin : local_write
            reg enable;
            reg [127:0] values;
            always @(posedge clk) begin
                enable <= reset_n && weight_valid && (weight_slot==group);
                if (reset_n && enable) values <= weight_stage[128*stripe+:128];
            end
            // The registered selection and captured value belong to the same input beat.
            assign local_weights[128*stripe+:128]=values;
        end
        for (genvar lane=0;lane<64;lane=lane+1) begin : parity
            assign a_even[8*lane+:8]=activation_local[16*lane+:8];
            assign a_odd[8*lane+:8]=activation_local[(16*lane+8)+:8];
            assign b_even[8*lane+:8]=local_weights[16*lane+:8];
            assign b_odd[8*lane+:8]=local_weights[(16*lane+8)+:8];
        end
        cmac_dot_product_64 even_lanes (
            .clk(clk),.reset_n(reset_n),.valid_i(issue_local),.a(a_even),.b(b_even),
            .y(group_results[44*group+:22]),.valid_o(valid_even[group])
        );
        cmac_dot_product_64 odd_lanes (
            .clk(clk),.reset_n(reset_n),.valid_i(issue_local),.a(a_odd),.b(b_odd),
            .y(group_results[(44*group+22)+:22]),.valid_o(valid_odd[group])
        );
    end
endmodule
