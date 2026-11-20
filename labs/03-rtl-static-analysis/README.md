# Практическая работа №3 — статический анализ RTL OpenTitan

**Цель:** изучить линтинг SystemVerilog с использованием Verible и Verilator, проверить демонстрационный `crypto_core` и отдельные RTL-модули OpenTitan.

## Артефакты

- [`examples/crypto_core_vulnerable.sv`](examples/crypto_core_vulnerable.sv) — искусственный RTL-пример с небезопасными/сомнительными конструкциями для диагностики.
- [`examples/crypto_core_fixed.sv`](examples/crypto_core_fixed.sv) — первая редакция исправлений.
- [`examples/crypto_core_with_state_valid.sv`](examples/crypto_core_with_state_valid.sv) — редакция, в которой внутреннее состояние используется при формировании выхода.
- [`config/.rules.verible_lint`](config/.rules.verible_lint) и [`config/lint.vlt`](config/lint.vlt) — конфигурации линтеров из отчёта.
- [`report.md`](report.md) и [`img/`](img/) — полный ход исследования и семь исходных иллюстраций.

## Проверка демонстрационного примера

Из каталога этой работы:

```sh
verible-verilog-lint --rules_config=config/.rules.verible_lint examples/crypto_core_vulnerable.sv
verilator --lint-only -Wall config/lint.vlt examples/crypto_core_vulnerable.sv

# Версия после исправлений:
verilator --lint-only -Wall config/lint.vlt examples/crypto_core_with_state_valid.sv
```

Предупреждения на первом примере ожидаемы и являются предметом исследования. На результаты влияет версия инструмента.

## Анализ модулей OpenTitan

При наличии исходников OpenTitan в `../../../opentitan`:

```sh
verible-verilog-lint ../../../opentitan/hw/ip/aes/rtl/aes_core.sv
verilator --lint-only -Wall -I../../../opentitan/hw/ip/prim/rtl \
  ../../../opentitan/hw/ip/prim/rtl/prim_cipher_pkg.sv \
  ../../../opentitan/hw/ip/prim/rtl/prim_lfsr.sv
```

Для RTL OpenTitan важны зависимости пакетов и параметры конфигурации. Сообщения линтеров нельзя автоматически считать уязвимостями продукта.

[Полный отчёт со скриншотами](report.md)
