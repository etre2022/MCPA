module mcpa_nvdla_top #(
    parameter MAC_COUNT = 16
)(
    input wire clk,
    input wire reset_n,
    input wire load_valid,
    output wire load_ready,
    input wire load_weight,
    input wire [10:0] load_addr,
    input wire [7:0] load_byte,
    input wire start,
    output wire start_ready,
    input wire [10:0] data_addr,
    input wire [10:0] weight_base,
    input wire [2:0] scenario,
    output reg done,
    output reg failed,
    input wire [3:0] result_index,
    output wire [43:0] result_data,
    output wire source_req, source_weight,
    output wire [10:0] source_addr,
    output wire [31:0] source_id,
    input wire source_valid, source_integrity_ok, response_weight,
    input wire [10:0] response_addr,
    input wire [31:0] response_id,
    input wire [1023:0] response_word
);
    reg reset_in=0, internal_reset_n=0;
    always @(posedge clk) begin
        reset_in <= reset_n;
        internal_reset_n <= reset_in;
    end
`ifndef SYNTHESIS
    initial if (MAC_COUNT != 16) $fatal(1,"The CMAC array requires sixteen paired dot-product groups");
`endif
    localparam IDLE=0, REQUEST=1, FETCH=2, MAC_START=3, MAC_WAIT=4, ACT_DISTRIBUTE=5, ACT_DISTRIBUTE_2=6;
    reg [2:0] state, profile;
    reg [10:0] act_addr, this_weight;
    reg [3:0] slot;
    reg capture_seen;

    reg [6:0] byte_index;
    reg store_pending, store_weight;
    reg [10:0] store_addr;
    reg [1023:0] store_word;
    wire store_ready, issue_ready, terminal_valid, terminal_failed;
    wire operands_valid;
    wire [1023:0] activation_tap, weight_tap;
    reg [1023:0] activation;

    reg [31:0] fetch_id;
    always @(posedge clk) begin
        if (!internal_reset_n)
            fetch_id <= 0;
        else if (state == REQUEST && issue_ready)
            fetch_id <= fetch_id + 1'b1;
    end
    wire inject_reject = profile == 3'd1 || profile == 3'd3 || profile == 3'd4;
    wire [71:0] flip = inject_reject ? 72'h10001 : 72'b0;
    wire [7:0] cert_flip = profile == 3'd2 ? 8'h1 : 8'b0;
    assign load_ready = reset_n && internal_reset_n && state == IDLE && !store_pending;
    assign start_ready = load_ready && byte_index == 0 && !load_valid;

    operand_fetch_recovery fetch_with_recovery (
        .clk(clk), .reset_n(internal_reset_n), .data_flip(flip), .cert_flip(cert_flip),
        .load_valid(store_pending), .load_weight(store_weight), .load_ready(store_ready),
        .load_addr(store_addr), .load_word(store_word),
        .issue_valid(state == REQUEST), .issue_ready(issue_ready),
        .issue_id(fetch_id), .data_addr(act_addr), .weight_addr(this_weight),
        .source_req(source_req), .source_weight(source_weight), .source_id(source_id), .source_addr(source_addr),
        .source_valid(source_valid), .source_integrity_ok(source_integrity_ok), .response_weight(response_weight),
        .response_id(response_id), .response_addr(response_addr), .response_word(response_word),
        .terminal_valid(terminal_valid), .terminal_ready(state == FETCH),
        .terminal_failed(terminal_failed),
        .operands_valid(operands_valid), .data_observed(activation_tap), .weight_observed(weight_tap)
    );

    wire [43:0] results [0:MAC_COUNT-1];
    assign result_data = results[result_index[$clog2(MAC_COUNT)-1:0]];
    wire [1023:0] relay_activation [0:1];
    for (genvar relay=0; relay<2; relay=relay+1) begin : activation_relay
        reg [1023:0] relay_word;
        always @(posedge clk) relay_word <= activation;
        assign relay_activation[relay]=relay_word;
    end
    wire [1023:0] activation_local [0:3];
    for (genvar region=0; region<4; region=region+1) begin : activation_group
        // Four distributed copies follow the last fetch and precede compute.
        // Unconditional updates remove a shared 4096-load data register enable.
        reg [1023:0] local_act;
        always @(posedge clk) local_act <= relay_activation[region/2];
        assign activation_local[region]=local_act;
    end
    wire [1023:0] weight_relay_data [0:1];
    wire [3:0] weight_relay_slot [0:1];
    wire [1:0] weight_relay_valid;
    for (genvar bridge=0; bridge<2; bridge=bridge+1) begin : weight_relay
        reg [1023:0] relay_word;
        reg [3:0] relay_slot;
        reg relay_write;
        always @(posedge clk) begin
            relay_word <= weight_tap;
            relay_slot <= slot;
            relay_write <= internal_reset_n && state == FETCH && operands_valid && slot[1] == bridge;
        end
        assign weight_relay_data[bridge]=relay_word;
        assign weight_relay_slot[bridge]=relay_slot;
        assign weight_relay_valid[bridge]=relay_write;
    end
    wire [1023:0] weight_buffer [0:3];
    wire [3:0] weight_ready_pulse;
    wire [3:0] weights_to_slot [0:3];
    for (genvar region=0; region<4; region=region+1) begin : weight_distribution
        reg [1023:0] local_weight;
        reg local_write;
        reg [3:0] local_slot;
        always @(posedge clk) begin
            local_weight <= weight_relay_data[region/2];
            local_slot <= weight_relay_slot[region/2];
            local_write <= internal_reset_n && weight_relay_valid[region/2] && weight_relay_slot[region/2][1:0] == region;
        end
        assign weight_buffer[region]=local_weight;
        assign weight_ready_pulse[region]=local_write;
        assign weights_to_slot[region]=local_slot;
    end
    // The low two slot bits select the cluster and the high bits select its group.
    wire [3:0] cluster_seen;
    for (genvar region=0;region<4;region=region+1) begin : distributed_compute
        reg launch, local_reset;
        reg captured;
        assign cluster_seen[region] = captured;
        wire [175:0] packet;
        wire packet_valid;
        always @(posedge clk) begin
            local_reset <= internal_reset_n;
            launch <= internal_reset_n && state == MAC_START;
        end
        cmac_cluster cluster (
            .clk(clk),.reset_n(local_reset),.activation(activation_local[region]),
            .weight(weight_buffer[region]),.weight_slot(weights_to_slot[region][3:2]),
            .weight_valid(weight_ready_pulse[region]),.issue(launch),
            .results(packet),.done(packet_valid)
        );
        wire capture = internal_reset_n && state==MAC_WAIT && packet_valid;
        always @(posedge clk) begin
            if (!internal_reset_n || state==MAC_START) captured<=1'b0;
            else if (capture) captured<=1'b1;
        end
        for (genvar group=0;group<4;group=group+1) begin : result_bank
            reg [43:0] local_result;
            always @(posedge clk) if (capture) local_result<=packet[44*group+:44];
            assign results[4*group+region]=local_result;
        end
    end

    always @(posedge clk) begin
        if (!internal_reset_n) begin
            byte_index <= 0;
            store_pending <= 0;
            store_weight <= 0;
            store_addr <= 0;
        end else if (store_pending && store_ready) begin
            store_pending <= 0;
        end else if (load_valid && load_ready) begin
            if (byte_index == 0) begin
                store_addr <= load_addr;
                store_weight <= load_weight;
            end
            store_word[8*byte_index+:8] <= load_byte;
            byte_index <= byte_index + 1'b1;
            if (byte_index == 127) store_pending <= 1;
        end
    end

    always @(posedge clk) begin
        if (!internal_reset_n) begin
            state <= IDLE;
            profile <= 0;
            act_addr <= 0;
            this_weight <= 0;
            slot <= 0;
            capture_seen <= 0;
            done <= 0;
            failed <= 0;
        end else begin
            case (state)
                IDLE: if (start && start_ready) begin
                    act_addr <= data_addr;
                    this_weight <= weight_base;
                    profile <= scenario;
                    slot <= 0;
                    done <= 0;
                    failed <= 0;
                    state <= REQUEST;
                end
                REQUEST: if (issue_ready) begin
                    capture_seen <= 0;
                    state <= FETCH;
                end
                FETCH: begin
                    if (operands_valid) begin
                        if (slot == 0) activation <= activation_tap;
                        capture_seen <= 1;
                    end
                    if (terminal_valid) begin
                        if (terminal_failed || !capture_seen) begin
                            failed <= 1;
                            done <= 1;
                            state <= IDLE;
                        end else if (slot == MAC_COUNT-1) begin
                            state <= ACT_DISTRIBUTE;
                        end else begin
                            slot <= slot + 1'b1;
                            this_weight <= this_weight + 1'b1;
                            state <= REQUEST;
                        end
                    end
                end
                ACT_DISTRIBUTE: state <= ACT_DISTRIBUTE_2;
                ACT_DISTRIBUTE_2: state <= MAC_START;
                MAC_START: state <= MAC_WAIT;
                MAC_WAIT: if (&cluster_seen) begin
                    done <= 1;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
