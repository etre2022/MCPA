module sync_ram_1rw #(parameter WIDTH = 128) (
    input wire clk, input wire [10:0] addr, input wire ce, input wire write_en,
    input wire [WIDTH-1:0] data_in, output reg [WIDTH-1:0] data_out
);
    reg [WIDTH-1:0] storage [0:2047];
    always @(posedge clk)
        if (ce)
            if (write_en)
                storage[addr] <= data_in;
            else
                data_out <= storage[addr];
endmodule
