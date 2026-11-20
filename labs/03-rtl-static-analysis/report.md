
# Устновка verible 
```sh
wget -qO verible.tar.gz https://github.com/chipsalliance/verible/releases/download/v0.0-3622-g07b310a3/verible-v0.0-3622-g07b310a3-linux-static-x86_64.tar.gz
tar -xzf verible.tar.gz
export PATH=$PWD/verible-v0.0-3622-g07b310a3/bin:$PATH
```

# Уязвимый код
```C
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
```

# Создаем файл конфигурации правил Verible
```sh
cat << 'EOF' > .rules.verible_lint
+always-ff-non-blocking
-module-filename
-line-length
EOF
```

# Запускаем линтер
```sh
verible-verilog-lint --rules_config=.rules.verible_lint crypto_core.sv
```

# Результат 
![](./img/1.png)
- always-comb: Использование устаревшей конструкции always @(...). В стандарте SystemVerilog это нарушение ИБ-гайдлайнов, так как синтезатор может неверно трактовать блок (должно быть always_comb или always_ff)
 - Использование reg вместо logic: Устаревший тип данных, который может скрывать ошибки множественного управления (multiple drivers)
 - trailing-spaces: Наличие мусорных пробелов (нарушение чистоты кода)


# Запуск Verilator (Семантический анализ)
```sh
# Создаем конфигурацию Verilator для игнорирования незначительных warning
cat << 'EOF' > lint.vlt
`verilator_config
lint_off -rule DECLFILENAME
EOF

# Запускаем 
verilator --lint-only -Wall lint.vlt crypto_core.sv
```
# Результат 
![](./img/2.png)

 - LATCH (CWE-665: Improper Initialization): В комбинационном блоке always_comb отсутствовала ветвь else. Аппаратный синтезатор превратил бы это в защелку (latch). В криптографии это ведет к утечке состояния (State Retention) — остаточные данные ключа сохранились бы в схеме.
 - WIDTHTRUNC (CWE-681: Incorrect Conversion): Попытка записать 32-битный результат XOR в 16-битный регистр. Это критическая ошибка, ведущая к скрытой потере энтропии (половина ключа молча отбрасывалась).
 - UNUSEDSIGNAL (CWE-561: Dead Code): Наличие неиспользуемых сигналов отладочной шины и регистров. это маркер потенциальных закладок (hardware trojans) или забытых тестовых бэкдоров

# Исправление уязвимостей 
```C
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
```
# Результат
![](./img/3.png)

# Повтроное исправление 
```C
module crypto_core (
    input  logic        clk,
    input  logic        reset_n,
    input  logic [31:0] data_in,
    input  logic [31:0] secret_key,
    input  logic        start_enc,
    output logic [31:0] data_out,
    output logic        ready,
    output logic        state_valid
);

    logic [31:0] internal_state;
    logic [31:0] next_data;

    always_comb begin
        if (start_enc) begin
            next_data = data_in ^ secret_key;
        end else begin
            next_data = 32'h0;
        end
    end

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            internal_state <= 32'b0;
            data_out       <= 32'b0;
            ready          <= 1'b0;
        end else begin
            internal_state <= data_in ^ secret_key;
            data_out       <= next_data;
            ready          <= 1'b1;
        end
    end

    // Используем internal_state, чтобы Verilator не выдавал UNUSEDSIGNAL
    assign state_valid = (internal_state != 32'h0);

endmodule
```

# Результат
![](./img/4.png)

# Проверяем ядро AES из боевого репозитория
```sh
verible-verilog-lint ../opentitan/hw/ip/aes/rtl/aes_core.sv
```
# Результат
![](./img/5.png)

# Verilator: Проверяем аппаратный генератор LFSR
```
verilator --lint-only -Wall -I../opentitan/hw/ip/prim/rtl ../opentitan/hw/ip/prim/rtl/prim_lfsr.sv
```
# Результат
![](./img/6.png)
- Анализатор Verilator попытался проанализировать файл prim_lfsr.sv (аппаратный генератор псевдослучайных чисел), но остановил работу на строке 461:assign sbox_out[k*4 +: 4] = prim_cipher_pkg::PRINCE_SBOX4[sbox_in];
В этой строке используется криптографический S-box (табличная подстановка) от шифра PRINCE. Массив данных для этой подстановки хранится в отдельном SystemVerilog-пакете prim_cipher_pkg. Так как мы передали линтеру только один файл prim_lfsr.sv, Verilator не смог найти этот пакет, не понял, что такое PRINCE_SBOX4, и не смог вычислить ширину шины, прервав построение схемы.

# Корректный запуск
```sh
verilator --lint-only -Wall -I../opentitan/hw/ip/prim/rtl \
  ../opentitan/hw/ip/prim/rtl/prim_cipher_pkg.sv \
  ../opentitan/hw/ip/prim/rtl/prim_lfsr.sv
```
# Результат
![](./img/7.png)
Неиспользуемые параметры из пакета prim_cipher_pkg.sv:

- verilator сообщает, что параметры вроде PRINCE_SBOX4_INV, PRESENT_PERM32 и константы раундов не используются. Это библиотека. Пакет prim_cipher_pkg содержит все константы для шифров PRINCE и PRESENT. Генератору LFSR (prim_lfsr.sv) нужна только одна конкретная таблица (PRINCE_SBOX4), чтобы подмешивать энтропию. Остальные переменные из импортированного пакета остаются неиспользованными, и это нормальное поведение.

Неиспользуемые биты сигнала sbox_out (prim_lfsr.sv:350):

- Bits of signal are not used: 'sbox_out'[31:8]. Аппаратный LFSR в OpenTitan конфигурируется через параметры (параметризованный модуль). verilator не получив внешних параметров верхнего уровня (Top-Level), сгенерировал модуль с шириной по умолчанию (LfsrDw = 8 или подобное). Из 32 бит выхода S-Box модулю понадобились только младшие 8. Старшие 24 бита были отброшены (обрезаны). Инженеры OpenTitan знают об этом и допускают это в коде, так как синтезатор аппаратуры просто удалит эти «висящие» провода при финальной сборке кристалла без ущерба для безопасности.
