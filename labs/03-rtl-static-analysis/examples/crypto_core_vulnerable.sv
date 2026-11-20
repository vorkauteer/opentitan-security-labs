module crypto_core (
    input clk,
    input reset_n,
    input logic [31:0] data_in,
    input logic [31:0] secret_key,
    input logic start_enc,

    output logic [31:0] data_out,
    output logic ready
);

    reg [15:0] internal_state; 

    logic [7:0] unused_debug_bus;
    assign unused_debug_bus = 8'hFF;

    logic [31:0] next_data;
    always_comb begin
        if (start_enc) begin
            next_data = data_in ^ secret_key;
        end
    end

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            internal_state <= 16'b0;
            data_out <= 32'b0;
            ready <= 1'b0;
        end else begin
            internal_state <= data_in ^ secret_key; 
            data_out <= next_data;
            ready <= 1'b1;
        end
    end

endmodule
