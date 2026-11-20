module crypto_core (
    input  logic        clk,
    input  logic        reset_n,
    input  logic [31:0] data_in,
    input  logic [31:0] secret_key,
    input  logic        start_enc,

    output logic [31:0] data_out,
    output logic        ready
);

    logic [31:0] internal_state; 
    logic [31:0] next_data;

    // Устранена неявная защелка (добавлен default/else)
    always_comb begin
        if (start_enc) begin
            next_data = data_in ^ secret_key;
        end else begin
            next_data = 32'h0;
        end
    end

    // Использован современный always_ff вместо always
    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            internal_state <= 32'b0;
            data_out       <= 32'b0;
            ready          <= 1'b0;
        end else begin
            // Устранена потеря данных (internal_state теперь 32 бита)
            internal_state <= data_in ^ secret_key; 
            data_out       <= next_data;
            ready          <= 1'b1;
        end
    end

endmodule
