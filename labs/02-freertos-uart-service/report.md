# Листинг исходного кода UART-сервиса OpenTitan + FreeRTOS

**Практическая работа №2:** Разработка UART-сервиса генерации и выдачи криптографических ключей на платформе OpenTitan + FreeRTOS.

**Файл:** `sw/device/tests/freertos_uart_service_test.c`  
**Этап:** 3 — обмен командами и ответами между задачами FreeRTOS посредством очередей.  
**Примечание:** команды подаются из `test_main()`; приём через UART RX и генерация криптографических ключей на данном этапе не реализованы.

```c
// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
// Practical work 2, stage 3: FreeRTOS queue and command dispatcher.
// Commands are injected internally. UART RX and cryptographic keys are NOT implemented.

#include <stdbool.h>
#include <stdint.h>

#include "external/freertos/include/FreeRTOS.h"
#include "external/freertos/include/queue.h"
#include "sw/device/lib/runtime/log.h"
#include "sw/device/lib/testing/test_framework/check.h"
#include "sw/device/lib/testing/test_framework/ottf_main.h"

OTTF_DEFINE_TEST_CONFIG(.enable_concurrency = true);

typedef enum command_id {
  kCommandPing = 1,
  kCommandStatus = 2,
  kCommandGenerate = 3,
  kCommandUnknown = 255,
} command_id_t;

typedef struct command_message {
  uint32_t sequence;
  command_id_t command;
} command_message_t;

typedef struct command_response {
  uint32_t sequence;
  uint32_t status;
} command_response_t;

static QueueHandle_t request_queue;
static QueueHandle_t response_queue;

static void command_worker(void *unused) {
  (void)unused;
  for (uint32_t processed = 0; processed < 4; ++processed) {
    command_message_t req;
    while (xQueueReceive(request_queue, &req, 0) != pdTRUE) {
      ottf_task_yield();
    }
    command_response_t resp = {.sequence = req.sequence, .status = 0};
    switch (req.command) {
      case kCommandPing:
        LOG_INFO("UART_SERVICE PONG seq=%u", req.sequence);
        break;
      case kCommandStatus:
        LOG_INFO("UART_SERVICE STATUS READY seq=%u", req.sequence);
        break;
      case kCommandGenerate:
        // Do not claim that a key has been generated before CSRNG is integrated.
        resp.status = 2;
        LOG_INFO("UART_SERVICE ERR NOT_IMPLEMENTED GENERATE seq=%u", req.sequence);
        break;
      default:
        resp.status = 1;
        LOG_INFO("UART_SERVICE ERR UNKNOWN_COMMAND seq=%u", req.sequence);
        break;
    }
    CHECK(xQueueSend(response_queue, &resp, 0) == pdTRUE,
          "Response queue is full");
    ottf_task_yield();
  }
  LOG_INFO("UART_SERVICE WORKER_DONE");
  ottf_task_delete_self();
}

bool test_main(void) {
  LOG_INFO("UART_SERVICE STAGE3 START");
  request_queue = xQueueCreate(4, sizeof(command_message_t));
  response_queue = xQueueCreate(4, sizeof(command_response_t));
  CHECK(request_queue != NULL && response_queue != NULL,
        "Unable to create FreeRTOS queues");
  CHECK(ottf_task_create(command_worker, "cmd_worker", 1024, 0),
        "Unable to create worker task");

  const command_id_t commands[] = {
      kCommandPing, kCommandStatus, kCommandGenerate, kCommandUnknown};
  const uint32_t expected_status[] = {0, 0, 2, 1};
  for (uint32_t i = 0; i < 4; ++i) {
    command_message_t req = {.sequence = i + 1, .command = commands[i]};
    CHECK(xQueueSend(request_queue, &req, 0) == pdTRUE,
          "Unable to enqueue command");
    command_response_t resp;
    bool received = false;
    for (uint32_t attempts = 0; attempts < 1000; ++attempts) {
      if (xQueueReceive(response_queue, &resp, 0) == pdTRUE) {
        received = true;
        break;
      }
      ottf_task_yield();
    }
    CHECK(received, "No response from worker");
    CHECK(resp.sequence == i + 1 && resp.status == expected_status[i],
          "Incorrect response");
    LOG_INFO("UART_SERVICE RESPONSE_OK seq=%u status=%u", resp.sequence,
             resp.status);
  }
  LOG_INFO("FREERTOS_QUEUE_COMMANDS_OK");
  return true;
}
```

---

## Краткий разбор основных блоков программы

### 1. Подключение библиотек и включение FreeRTOS

Подключаются стандартные типы C, API FreeRTOS для очередей, журналирование OpenTitan и тестовый фреймворк OTTF. Строка `OTTF_DEFINE_TEST_CONFIG(.enable_concurrency = true);` включает выполнение `test_main()` в задаче FreeRTOS. Без этой настройки тест запускался бы в обычном однозадачном режиме.

### 2. Описание команд и структур сообщений

Перечисление `command_id_t` задаёт четыре варианта запроса: `PING`, `STATUS`, `GENERATE` и неизвестную команду. Структура `command_message_t` содержит номер запроса (`sequence`) и идентификатор команды (`command`). Структура `command_response_t` содержит номер запроса и код результата (`status`). Номер последовательности позволяет сопоставить ответ с отправленным запросом.

### 3. Создание очередей

Переменные `request_queue` и `response_queue` хранят дескрипторы двух очередей. В `test_main()` они создаются вызовами `xQueueCreate(4, sizeof(...))`: каждая вмещает до четырёх сообщений соответствующего типа. `CHECK` останавливает тест при неудачном создании очередей.

### 4. Рабочая задача `command_worker()`

Задача выполняет четыре итерации. Она ожидает очередной запрос через `xQueueReceive(request_queue, &req, 0)`. Если очередь пуста, вызывает `ottf_task_yield()`, добровольно уступая процессор другим задачам. Далее оператор `switch` выбирает обработчик команды:

| Команда | Поведение | Код состояния |
|---|---|---|
| `PING` | Выводит `PONG` | `0` |
| `STATUS` | Выводит `STATUS READY` | `0` |
| `GENERATE` | Сообщает `NOT_IMPLEMENTED` | `2` |
| Неизвестная | Сообщает `UNKNOWN_COMMAND` | `1` |

После обработки задача отправляет структуру ответа в `response_queue` с помощью `xQueueSend()`. Закончив четыре запроса, выводит `WORKER_DONE` и удаляет саму себя через `ottf_task_delete_self()`.

### 5. Основная задача `test_main()`

Функция создаёт обе очереди, запускает рабочую задачу через `ottf_task_create()` и последовательно отправляет четыре тестовых команды. Для каждого запроса она ожидает ответ, периодически вызывая `ottf_task_yield()`, чтобы рабочая задача могла продолжить выполнение.

### 6. Проверка корректности ответов

Массив `expected_status[] = {0, 0, 2, 1}` задаёт ожидаемые результаты. Для каждого ответа `CHECK` проверяет одновременно номер последовательности и код состояния. Если ответ не получен за 1000 попыток опроса либо данные не совпадают, тест завершается ошибкой. При успехе выводится `RESPONSE_OK`, а после всех проверок — `FREERTOS_QUEUE_COMMANDS_OK`.

### 7. Результат и границы реализации

Возврат `true` из `test_main()` означает успешное выполнение предусмотренных проверок; тестовый фреймворк затем выводит `PASS!`. Журнальные сообщения передаются через консоль OTTF, использующую UART. **Важно:** команды в этом листинге создаются программно внутри теста, а не принимаются с UART RX. `GENERATE` не создаёт ключ: подключение CSRNG и выдача ключевого материала остаются следующими этапами работы.
