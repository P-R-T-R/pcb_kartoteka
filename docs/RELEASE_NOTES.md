# PCB Kartoteka 0.11.1

Исправлено чтение данных через 30 маршрутов Integration API v2, совместимых с v1. Запросы к проектам, платам, изделиям и составам теперь корректно обрабатывают параметры и учитывают права ключа. Ранее часть таких запросов завершалась ошибками 422 или 500.

Менять действующие ключи и клиентские запросы не требуется. API v1 сохранён.

[Скачать ZIP](https://github.com/P-R-T-R/pcb_kartoteka/releases/download/v0.11.1/PCB-Kartoteka-0.11.1-linux-amd64.zip) · [Установка](https://github.com/P-R-T-R/pcb_kartoteka/releases/download/v0.11.1/INSTALL.md) · [Обновление](https://github.com/P-R-T-R/pcb_kartoteka/releases/download/v0.11.1/UPGRADE.md)

Для обновления с 0.9.2, 0.10.1 или 0.11.0 распакуйте ZIP в новый каталог на том же сервере и выполните `sh upgrade.sh`.

Для новой установки укажите свой адрес в доверенной локальной сети.

```sh
sh install.sh --url http://192.168.1.20:18003
```
