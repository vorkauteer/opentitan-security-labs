module vulnerable_fsm(input clk, input rst, input ctl, output reg outp);
    reg [2:0] state;

    always @(posedge clk) begin
        if (rst) begin
            state <= 3'd0; // Начальное состояние (INIT)
            outp <= 0;
        end else begin
            case (state)
                3'd0: state <= 3'd1; // INIT -> S1
                3'd1: state <= 3'd2; // S1 -> S2
                3'd2: if (ctl) state <= 3'd3; 
                      else     state <= 3'd5;

                // S3: Если условие (ctl & !ctl) ложно (а оно ложно всегда), 
                // автомат остается в S3 навсегда. Это ТУПИКОВОЕ СОСТОЯНИЕ (Deadlock).
                3'd3: if (ctl & !ctl) state <= 3'd4; 

                // S4: Сюда невозможно попасть, так как переход из S3 мертв. 
                // Это НЕДОСТИЖИМОЕ СОСТОЯНИЕ (Unreachable).
                3'd4: state <= 3'd0; 

                // S5 и S6 бесконечно переключаются друг в друга. 
                // Это ВЗАИМОБЛОКИРОВКА (Livelock).
                3'd5: state <= 3'd6;
                3'd6: state <= 3'd5;
            endcase
        end
    end
endmodule
