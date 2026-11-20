# Практическая работа №4 — анализ конечных автоматов (FSM)

**Цель:** исследовать извлечение переходов FSM из SystemVerilog средствами Yosys и представить типовые дефекты управляющей логики.

## Артефакты

- [`examples/vulnerable_fsm_initial.sv`](examples/vulnerable_fsm_initial.sv) — первый демонстрационный автомат.
- [`examples/vulnerable_fsm_observable.sv`](examples/vulnerable_fsm_observable.sv) — вариант, в котором состояния влияют на выход `outp`.
- [`scripts/extract_fsm.ys`](scripts/extract_fsm.ys) — первоначальная попытка обработки `uart_tx.sv` OpenTitan.
- [`scripts/extract_demo.ys`](scripts/extract_demo.ys) — сценарий для демонстрационного автомата.
- [`graphs/demo_fsm.dot`](graphs/demo_fsm.dot) — **вручную составленный** пример графа переходов.
- [`report.md`](report.md) и [`img/`](img/) — исходный ход эксперимента и пять иллюстраций.

## Рассматриваемые дефекты

- **Deadlock:** состояние S3 не имеет реально исполнимого выхода из-за условия `ctl & !ctl`.
- **Unreachable state:** состояние S4 недостижимо из начального состояния.
- **Livelock:** состояния S5 и S6 образуют замкнутый цикл переходов.

## Команды

Из каталога этой работы:

```sh
# Анализ демонстрационного RTL
 yosys -s scripts/extract_demo.ys

# Попытка разбора реального UART RTL OpenTitan (может завершиться ошибкой парсера)
 yosys -s scripts/extract_fsm.ys

# Визуализация подготовленного авторами графа
 dot -Tpng graphs/demo_fsm.dot -o demo_fsm.png
```

**Важно:** `fsm_export` создаёт файл KISS2, а не DOT. Поэтому `demo_fsm.dot` здесь не выведен автоматически из Yosys — это ручная визуализация переходов. При необходимости автоматического построения графа нужен отдельный этап конвертации KISS2 → DOT. Также используемый Yosys в исходном исследовании не распарсил некоторые конструкции `uart_reg_pkg.sv`; успешное извлечение автомата из реального `uart_tx` в отчёте не подтверждено.

[Полный отчёт со скриншотами](report.md)
