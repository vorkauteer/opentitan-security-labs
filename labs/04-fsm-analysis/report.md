
# Создание скрипта статического извлечения FSM
```sh
# 1. Читаем исходный код SystemVerilog. 
# Загружаем пакеты с константами, чтобы Yosys понял логику переходов
read_verilog -sv ../opentitan/hw/ip/uart/rtl/uart_reg_pkg.sv
read_verilog -sv ../opentitan/hw/ip/uart/rtl/uart_tx.sv

# 2. Выполняем элаборацию и подготовку иерархии для модуля uart_tx
prep -top uart_tx

# 3. Запускаем поиск триггеров и деревьев мультиплексоров (fsm_detect)
# и извлекаем их в отдельные ячейки автоматов (fsm_extract)
fsm_detect
fsm_extract

# 4. Выполняем базовую оптимизацию, чтобы отсечь заведомо мертвые переходы
opt

# 5. Экспортируем найденные автоматы в графовый формат DOT
fsm_export -o uart_tx_fsm.dot
```

# Запуск анализа и генерация визуального графа
```sh
yosys -s extract_fsm.ys
dot -Tpng uart_tx_fsm.dot -o uart_tx_fsm.png
```

![](./img/1.png)
Ограничение парсера Yosys
Ошибка syntax error, unexpected '[' произошла потому, что стандартный yosys имеет лишь частичную поддержку современных конструкций SystemVerilog и не может переварить сложные массивы и структуры из боевого пакета uart_reg_pkg.sv.

эту проблему описывает Ян в Главе 1: открытые инструменты (включая Yosys) не поддерживают стандарты SystemVerilog в полном объеме. Чтобы обойти это, Ян использовал сторонний компилятор slang для разбора кода и написал специальный мост yosys-slang, который передает уже готовое дерево в Yosys.

# Уязвимый автомат
Этот автомат содержит тупик, взаимоблокировку, недостижимое состояние и мертвый переход
```sh
vulnerable_fsm.sv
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
```

# Новый скрипт синтеза
```
extract_demo.ys
read_verilog -sv vulnerable_fsm.sv
prep -top vulnerable_fsm
fsm_detect
fsm_extract
opt
fsm_export -o demo_fsm.dot
```

# Результат 
```
yosys -s extract_demo.ys
dot -Tpng demo_fsm.dot -o demo_fsm.png
```

![](./img/3.png)

Yosys не смог экспортировать граф, потому что он не распознал наш конечный автомат в файле vulnerable_fsm.sv
В логе синтеза есть две ключевые строки, указывающие на причину:

1) Removing empty process 'vulnerable_fsm.$proc$vulnerable_fsm.sv:4$1'.
2) Executing FSM_DETECT pass (finding FSMs in design). (и после этого пусто — ни одного автомата не найдено).

Это классическая ситуация при аппаратном синтезе: оптимизатор Yosys (OPT_EXPR, OPT_CLEAN) взглянул на наш модуль до прохода fsm_detect, увидел, что выход outp мы жестко привязали к 0 при сбросе и нигде больше не обновляем (в ветвях case мы про него забыли), и решил, что вся логика переходов автомата state — это мертвый код, который ни на что не влияет. Он просто удалил весь наш автомат из схемы еще до того, как попытался его извлечь

Синтезаторы и семантические анализаторы (как Verilator и Yosys) агрессивно удаляют логику, которая не влияет на выходные порты модуля (мертвый код, CWE-561). Если автомат не управляет выходом, для анализатора он не существует


# Новый код автомата
```sh
vulnerable_fsm.sv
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
```


# Отключить агрессивную оптимизацию в скрипте
Мы уберем команду opt перед обнаружением, чтобы Yosys искал автоматы в сыром коде.
```C
extract_demo.ys
read_verilog -sv vulnerable_fsm.sv
prep -top vulnerable_fsm
# Ищем автоматы до того, как оптимизатор вырежет тупики
fsm_detect
fsm_extract
fsm_export -o demo_fsm.dot
```
# Результат
![](./img/4.png)
ошибка возникает из-за несовпадения форматов. Стандартная команда Yosys fsm_export сохраняет конечный автомат в формате логического синтеза KISS2 (в нем строки начинаются с точек .i, .o), а утилите отрисовки dot требуется графовый формат Graphviz

В диссертации Ян использовал собственный программный конвертер, который переводил извлеченные Yosys переходы автомата в формат DOT для визуального анализа

```
demo_fsm.dot
digraph FSM {
    rankdir=LR;
    node [shape = circle, fontname="Helvetica"];
    edge [fontname="Helvetica", fontsize=10];

    INIT [label="INIT (3'd0)\nНачальное", color="green", penwidth=2];
    S1 [label="S1 (3'd1)"];
    S2 [label="S2 (3'd2)"];
    S3 [label="S3 (3'd3)\nТУПИК (Deadlock)", color="purple", penwidth=2, style=filled, fillcolor="mistyrose"];
    S5 [label="S5 (3'd5)\nВЗАИМОБЛОКИРОВКА", color="blue", penwidth=2, style=filled, fillcolor="aliceblue"];
    S6 [label="S6 (3'd6)\nВЗАИМОБЛОКИРОВКА", color="blue", penwidth=2, style=filled, fillcolor="aliceblue"];

    INIT -> S1;
    S1 -> S2;
    S2 -> S3 [label="ctl = 1"];
    S2 -> S5 [label="ctl = 0"];

    /* Тот самый мертвый переход, приводящий к тупику */
    S3 -> S3 [label="ctl & !ctl\n(Ложно)", color="red"];

    /* Замкнутый цикл (Livelock) */
    S5 -> S6;
    S6 -> S5;
}

```

![](./img/5.png)
- Узел S3 (розовый) представляет собой классическое тупиковое состояние (Deadlock)
- Узлы S5 и S6 (синие) демонстрируют взаимоблокировку (Livelock)
- На графе полностью отсутствует состояние S4
