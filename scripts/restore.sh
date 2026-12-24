#!/bin/sh
set -eu
. "$(dirname -- "$0")/backup.sh"

mode=core
confirmation=RESTORE
writers='gateway backend audit-maintenance activity-service'
if [ "${1:-}" = --activity ]; then
    shift
    mode=activity
    confirmation=RESTORE_ACTIVITY
    writers=activity-service
fi
[ "$#" -eq 1 ] && [ -f "$1" ] || fail 'Укажите файл .dump, созданный скриптом резервного копирования этого выпуска.'

prepare
staging=$(mktemp -d "$state/.restore.XXXXXXXX")
archive=$staging/archive.dump
cp -- "$1" "$archive"
check_archive || fail 'Восстановление отклонено: архив неполный или не соответствует базе и истории схемы.'

running=
for writer in $writers; do
    if [ -z "$(compose ps -q "$writer")" ]; then continue; fi
    id=$(container_for "$writer") || fail 'Не удалось подтвердить принадлежность работающей службы этому каталогу.'
    running="$running $id"
done

printf 'Проект %s, база %s. Для замены данных введите %s: ' "$project" "$db_name" "$confirmation"
read -r answer && [ "$answer" = "$confirmation" ] || fail 'Восстановление отменено.'
if [ -n "$running" ]; then
    docker stop $running >/dev/null || fail 'Не удалось остановить запись в базу.'
fi

resume() {
    if [ -n "$running" ]; then docker start $running >/dev/null; fi
}

active=$(query "SELECT count(*) FROM pg_stat_activity WHERE backend_type='client backend' AND pid <> pg_backend_pid() AND datname=current_database()" 2>/dev/null) || active=unknown
if [ "$active" != 0 ]; then
    resume || fail 'Обнаружены подключения. Не удалось повторно запустить службы.'
    fail 'Восстановление отклонено: к базе ещё подключены клиенты или проверка недоступна.'
fi

# Restore objects and ACLs in one transaction on the existing database.
# No database or volume is dropped, and any replay error rolls back all DDL and data changes.
if ! database pg_restore --clean --if-exists --single-transaction --exit-on-error < "$archive" >/dev/null 2>&1; then
    resume || fail 'Восстановление отменено. Не удалось повторно запустить службы.'
    fail 'Восстановление не выполнено. Изменения данных отменены транзакцией.'
fi

current_history=$(query "$history_query" 2>/dev/null) || fail 'Не удалось проверить восстановленную схему. Службы записи остановлены.'
[ "$current_history" = "$expected_history" ] || fail 'Не подтверждена история восстановленной схемы. Службы записи остановлены.'
if ! resume; then
    if [ -n "$running" ]; then docker stop $running >/dev/null 2>&1 || :; fi
    fail 'Данные восстановлены, но запуск служб не удался.'
fi
printf 'Восстановление завершено для проекта %s и базы %s.\n' "$project" "$db_name"
