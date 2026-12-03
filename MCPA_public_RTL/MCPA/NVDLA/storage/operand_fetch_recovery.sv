module operand_fetch_recovery #(parameter TIMEOUT = 16) (
    input wire clk, reset_n,
    input wire [71:0] data_flip, input wire [7:0] cert_flip,
    input wire load_valid, load_weight, output wire load_ready,
    input wire [10:0] load_addr, input wire [1023:0] load_word,
    input wire issue_valid, output wire issue_ready, input wire [31:0] issue_id,
    input wire [10:0] data_addr, weight_addr,
    output wire source_req, source_weight, output wire [31:0] source_id, output wire [10:0] source_addr,
    input wire source_valid, source_integrity_ok, response_weight,
    input wire [31:0] response_id, input wire [10:0] response_addr, input wire [1023:0] response_word,
    output wire terminal_valid, input wire terminal_ready,
    output reg terminal_failed,
    output wire operands_valid, output wire [1023:0] data_observed, weight_observed
);
    localparam IDLE=0,
               CHECK=2,
               SOURCE=3,
               REWRITE=4,
               REPLAY=5,
               RECHECK=6,
               DELIVER=7,
               OFFER=9,
               CHECK_DECIDE=10,
               RECHECK_DECIDE=11,
               RECHECK_COMMIT=12,
               CHECK_COMMIT=13,
               RECHECK_COMPARE_DONE=14,
               RECHECK_REDUCE=15,
               CHECK_CAPTURE=16,
               RECHECK_CAPTURE=17,
               CHECK_DECODE=18,
               RECHECK_DECODE=19,
               REWRITE_DRAIN=20;
    reg [4:0] state;
    reg [31:0] id, age;
    reg [10:0] daddr, waddr;
    reg weight_pending, other_pending;
    reg [1023:0] trusted_word, data_operand, weight_operand;
    assign operands_valid = reset_n && state == DELIVER;
    assign data_observed = data_operand;
    assign weight_observed = weight_operand;
    assign load_ready = reset_n && state == IDLE;
    reg prior_write;
    assign issue_ready = load_ready && !load_valid && !prior_write;
    assign source_req = reset_n && state == SOURCE;
    assign source_id = id;
    assign source_weight = weight_pending;
    assign source_addr = weight_pending ? waddr : daddr;
    assign terminal_valid = reset_n && state == OFFER;
    wire match_resp = source_valid && response_id == id && response_addr == source_addr && response_weight == weight_pending;
    wire issue_read = issue_valid && issue_ready;
    wire read_data = reset_n && (issue_read || (state == REPLAY && !weight_pending));
    wire [10:0] read_daddr = issue_read ? data_addr : daddr;
    wire [10:0] read_waddr = issue_read ? weight_addr : waddr;
    wire read_weight = reset_n && (issue_read || (state == REPLAY && weight_pending));
    wire write_data = (load_ready && load_valid && !load_weight) || (reset_n && state == REWRITE && !weight_pending);
    wire write_weight = (load_ready && load_valid && load_weight) || (reset_n && state == REWRITE && weight_pending);
    always @(posedge clk) prior_write <= write_data || write_weight;
    wire [1023:0] write_word = state == REWRITE ? trusted_word : load_word;
    wire [10:0] d_bad_addr, w_bad_addr;
    wire [15:0] data_accept, weight_accept;
    wire data_read_valid, weight_read_valid;
    wire [1023:0] d_out, w_out;
    protected_operand_bank data_domain(clk, read_data, read_daddr, write_data, state == REWRITE ? daddr : load_addr,
                           write_word, d_out, d_bad_addr, state == CHECK ? data_flip : 72'b0, state == CHECK ? cert_flip : 8'b0, data_accept, data_read_valid);
    protected_operand_bank weight_domain(clk, read_weight, read_waddr, write_weight, state == REWRITE ? waddr : load_addr,
                             write_word, w_out, w_bad_addr, 72'b0, 8'b0, weight_accept, weight_read_valid);
    // Capture the lane decisions with their data. Release follows the registered decision.
    reg sampled_addr_mismatch;
    reg [15:0] data_lane_accept, weight_lane_accept;
    reg [15:0] data_lane_deny, weight_lane_deny;
    reg data_sample_valid, weight_sample_valid;
    reg data_invalid, weight_invalid;
    wire sampled_d_reject=!(data_sample_valid && !data_invalid && (&data_lane_accept) && !(|data_lane_deny));
    wire sampled_w_reject=!(weight_sample_valid && !weight_invalid && (&weight_lane_accept) && !(|weight_lane_deny));
    wire sample = state == CHECK_CAPTURE || state == RECHECK_CAPTURE;
    always @(posedge clk) if (sample) begin
        data_lane_accept <= data_accept;
        weight_lane_accept <= weight_accept;
        data_sample_valid <= data_read_valid;
        data_invalid <= !data_read_valid;
        data_lane_deny <= ~data_accept;
        weight_sample_valid <= weight_read_valid;
        weight_invalid <= !weight_read_valid;
        weight_lane_deny <= ~weight_accept;
        sampled_addr_mismatch <= weight_pending ? w_bad_addr != waddr : d_bad_addr != daddr;
    end
    wire [15:0] mismatch;
    wire recheck_ok;
    for (genvar group = 0; group < 16; group = group + 1) begin : operand_group
        localparam LO = 64*group;
        reg [63:0] data_shadow, weight_shadow;
        reg [3:0] data_chunk_mismatch, weight_chunk_mismatch;
        reg data_mismatch, weight_mismatch;
        // This comparison is only consumed in RECHECK_COMPARE_DONE. Free-running
        // compare registers eliminate the central comparator write enable.
        for (genvar chunk=0;chunk<4;chunk=chunk+1) begin : compare_chunk
            localparam OFFSET=16*chunk;
            always @(posedge clk) begin
                data_chunk_mismatch[chunk] <= (data_shadow[OFFSET+:16] != trusted_word[(LO+OFFSET)+:16]);
                weight_chunk_mismatch[chunk] <= (weight_shadow[OFFSET+:16] != trusted_word[(LO+OFFSET)+:16]);
            end
        end
        always @(posedge clk) begin
            if (sample) begin
                data_shadow <= d_out[LO+:64];
                weight_shadow <= w_out[LO+:64];
            end
            data_mismatch <= |data_chunk_mismatch;
            weight_mismatch <= |weight_chunk_mismatch;
        end
        // Each 16-bit destination has a local copy of the commit enable.
        for (genvar commit_chunk=0;commit_chunk<4;commit_chunk=commit_chunk+1) begin : local_commit
            localparam OFFSET=16*commit_chunk;
            reg commit_data, commit_weight;
            always @(posedge clk) begin
                if (!reset_n) begin
                    commit_data <= 0;
                    commit_weight <= 0;
                end else begin
                    commit_data <= (state == CHECK_DECIDE && !sampled_d_reject) ||
                        (state == RECHECK_COMPARE_DONE && recheck_ok && !weight_pending);
                    commit_weight <= (state == CHECK_DECIDE && !sampled_w_reject) ||
                        (state == RECHECK_COMPARE_DONE && recheck_ok && weight_pending);
                end
                if (commit_data) data_operand[(LO+OFFSET)+:16] <= data_shadow[OFFSET+:16];
                if (commit_weight) weight_operand[(LO+OFFSET)+:16] <= weight_shadow[OFFSET+:16];
            end
        end
        assign mismatch[group] = weight_pending ? weight_mismatch : data_mismatch;
    end
    assign recheck_ok = !(sampled_addr_mismatch || (|mismatch) ||
                       (weight_pending ? sampled_w_reject : sampled_d_reject));

    always @(posedge clk) begin
        if (!reset_n) trusted_word <= 0;
        else if (state == SOURCE && match_resp) trusted_word <= response_word;
    end
    always @(posedge clk) begin
        if (!reset_n) begin
            state <= IDLE; id <= 0; age <= 0; daddr <= 0; waddr <= 0;
            weight_pending <= 0; other_pending <= 0; terminal_failed <= 0;
        end else begin
            case(state)
                IDLE: if (issue_valid && issue_ready) begin
                    id<=issue_id; daddr<=data_addr; waddr<=weight_addr; terminal_failed<=0;
                    state<=CHECK;
                end
                CHECK: state <= CHECK_DECODE;
                CHECK_DECODE: state <= CHECK_CAPTURE;
                CHECK_CAPTURE: state <= CHECK_DECIDE;
                CHECK_DECIDE: begin
                    if (sampled_d_reject || sampled_w_reject) begin
                        weight_pending<=!sampled_d_reject;
                        other_pending<=sampled_d_reject && sampled_w_reject;
                        age<=0; state<=SOURCE;
                    end else state<=CHECK_COMMIT;
                end
                CHECK_COMMIT: state<=DELIVER;
                SOURCE: begin
                    if (match_resp) begin
                        if (source_integrity_ok) state<=REWRITE;
                        else begin terminal_failed<=1; state<=OFFER; end
                    end else if (age==TIMEOUT-1) begin
                        terminal_failed<=1; state<=OFFER;
                    end else age<=age+1'b1;
                end
                REWRITE: state<=REWRITE_DRAIN;
                REWRITE_DRAIN: state<=REPLAY;
                REPLAY: state<=RECHECK;
                RECHECK: state <= RECHECK_DECODE;
                RECHECK_DECODE: state <= RECHECK_CAPTURE;
                RECHECK_CAPTURE: state <= RECHECK_DECIDE;
                RECHECK_DECIDE: state <= RECHECK_REDUCE;
                RECHECK_REDUCE: state <= RECHECK_COMPARE_DONE;
                RECHECK_COMPARE_DONE: begin
                    if (!recheck_ok) begin
                        terminal_failed<=1; state<=OFFER;
                    end else state<=RECHECK_COMMIT;
                end
                RECHECK_COMMIT: begin
                    if(other_pending) begin other_pending<=0; weight_pending<=1; age<=0; state<=SOURCE; end
                    else state<=DELIVER;
                end
                // Publish completion one cycle after the consumer samples the operands.
                DELIVER: state<=OFFER;
                OFFER: if(terminal_ready) begin
                    state<=IDLE;
                end
                default: state<=IDLE;
            endcase
        end
    end
endmodule
