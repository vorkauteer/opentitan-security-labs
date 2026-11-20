module vulnerable_fsm(input clk, input rst, input ctl, output reg outp);
    reg [2:0] state;

    always @(posedge clk) begin
        if (rst) begin
            state <= 3'd0;
            outp <= 1'b0;
        end else begin
            case (state)
                3'd0: begin state <= 3'd1; outp <= 1'b0; end
                3'd1: begin state <= 3'd2; outp <= 1'b1; end
                3'd2: if (ctl) state <= 3'd3; 
                      else     state <= 3'd5;

                // Тупик (Deadlock)
                3'd3: if (ctl & !ctl) state <= 3'd4; 

                // Недостижимое состояние (Unreachable)
                3'd4: begin state <= 3'd0; outp <= 1'b1; end

                // Взаимоблокировка (Livelock)
                3'd5: begin state <= 3'd6; outp <= 1'b0; end
                3'd6: begin state <= 3'd5; outp <= 1'b1; end
            endcase
        end
    end
endmodule
