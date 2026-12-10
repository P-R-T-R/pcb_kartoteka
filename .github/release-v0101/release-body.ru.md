Клиентский пакет PCB Kartoteka 0.10.1 исправляет порядок запуска Docker Compose. Задача настройки прав Activity для основной базы ждёт успешного завершения настройки роли аудита. Это устраняет конфликт одновременной выдачи прав PostgreSQL, который мог прервать установку пакета 0.10.0.

Пакет использует четыре публичных образа приложения 0.10.0 с прежними digest, схему Alembic `046_integration_audit_retention` и Integration API v1. Архив соответствующих сторонних исходников 0.10.0 повторно приложен с прежней контрольной суммой.

Сверьте SHA-256 и используйте ZIP 0.10.1 для новой установки или перехода с прежней версии. При переходе с пакета 0.10.0 сохраните `.env`, имя проекта Compose и тома. В ZIP также входит самостоятельный файл контекста Integration API для ИИ-агента.

[Установка](https://github.com/P-R-T-R/pcb_kartoteka/blob/v0.10.1/README.md) · [Обновление и восстановление](https://github.com/P-R-T-R/pcb_kartoteka/blob/v0.10.1/docs/OPERATIONS.md) · [Контекст Integration API](https://github.com/P-R-T-R/pcb_kartoteka/blob/v0.10.1/docs/api/PCB_KARTOTEKA_API_AGENT.md)
