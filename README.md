# PCB Kartoteka 0.11.0

Картотека печатных плат, изделий и их исполнений с историей изменений и Integration API.

Для установки и обновления используйте [официальный клиентский ZIP 0.11.0](https://github.com/P-R-T-R/pcb_kartoteka/releases/download/v0.11.0/PCB-Kartoteka-0.11.0-linux-amd64.zip). [SHA-256 архива](https://github.com/P-R-T-R/pcb_kartoteka/releases/download/v0.11.0/PCB-Kartoteka-0.11.0-linux-amd64.zip.sha256)

**Требования.** Сервер Linux/amd64, Docker Engine с плагином Docker Compose (с поддержкой `up --wait`), доступ к `ghcr.io` и свободный порт.

## Установка

Распакуйте ZIP в новый каталог на сервере. Из него выполните команду, подставив адрес сервера и свободный порт.

```sh
sh install.sh --url http://192.168.1.20:18003
```

Откройте показанный адрес. Войдите как `admin` с начальным паролем из `.pcb-kartoteka/initial-admin-password`, смените пароль и удалите этот файл. [Полная инструкция](docs/INSTALL.md) · [Настройка HTTPS](docs/OPERATIONS.md#https)

## Обновление

Проверьте поддерживаемые исходные версии в инструкции по обновлению. Приостановите внешнюю запись и сохраните прежний каталог установки и тома. Распакуйте новый ZIP в отдельный каталог на том же сервере и выполните из него команду.

```sh
sh upgrade.sh
```

Войдите с прежним паролем и проверьте данные перед возобновлением записи. [Подготовка к обновлению](docs/UPGRADE.md) · [Откат](docs/OPERATIONS.md#обновление-и-откат)

## Integration API

[Руководство на русском](docs/api/ru/PCB_KARTOTEKA_API_CLIENT_GUIDE.md) · [Руководство для агентов](docs/api/PCB_KARTOTEKA_API_AGENT.md) · [OpenAPI v1](docs/api/customer-openapi.json) · [OpenAPI v2](docs/api/customer-openapi-v2.json) · [Python-клиент v1](docs/api/pcb_client.py) · [Python-клиент v2](docs/api/altium_client.py)

[Эксплуатация и резервные копии](docs/OPERATIONS.md) · [Примечания к выпуску](docs/RELEASE_NOTES.md) · [Лицензии](licenses/README.md) · [Манифест выпуска](release-manifest.json)
