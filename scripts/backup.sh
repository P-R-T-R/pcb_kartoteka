#!/bin/sh
set -eu
umask 077

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

setting() {
    awk -v key="$1" '
        $0 ~ "^[[:space:]]*" key "[[:space:]]*=" {
            value = $0; sub(/^[^=]*=[[:space:]]*/, "", value)
            sub(/[[:space:]]*$/, "", value)
            if (value ~ /^".*"$/ || value ~ /^\047.*\047$/) value = substr(value, 2, length(value) - 2)
            count++
        }
        END { if (count != 1 || value == "") exit 1; print value }
    ' "$env_file"
}

compose() (
    for key in $(sed -n 's/^\([A-Z][A-Z0-9_]*\)=.*/\1/p' "$root/.env.example"); do
        unset "$key"
    done
    unset COMPOSE_FILE COMPOSE_PROJECT_NAME COMPOSE_ENV_FILES COMPOSE_PROFILES COMPOSE_DISABLE_ENV_FILE
    unset COMPOSE_REMOVE_ORPHANS COMPOSE_IGNORE_ORPHANS COMPOSE_COMPATIBILITY DOCKER_DEFAULT_PLATFORM
    docker compose --project-directory "$root" --env-file "$env_file" -p "$project" -f "$root/compose.yaml" "$@"
)

cleanup() {
    result=$?
    trap - EXIT
    if [ -n "$staging" ]; then
        rm -f -- "$staging/archive.dump" "$staging/toc" "$staging/migrations.sql" "$staging/migrations"
        rmdir -- "$staging"
    fi
    rmdir -- "$state/lock"
    exit "$result"
}

container_for() {
    id=$(compose ps -a -q "$1") || return 1
    case "$id" in ''|*[!0-9a-f]*) return 1 ;; esac
    identity=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}:{{index .Config.Labels "com.docker.compose.service"}}:{{index .Config.Labels "com.docker.compose.project.working_dir"}}:{{index .Config.Labels "com.docker.compose.project.config_files"}}' "$id") || return 1
    [ "$identity" = "$project:$1:$root:$root/compose.yaml" ] || return 1
    printf '%s\n' "$id"
}

database() {
    command=$1
    shift
    docker exec -i "$target" sh -ec '
        [ "$POSTGRES_USER" = "$1" ] && [ "$POSTGRES_DB" = "$2" ] || exit 1
        export PGPASSWORD="$POSTGRES_PASSWORD"
        command=$3
        shift 3
        exec "$command" -h 127.0.0.1 -w -U "$POSTGRES_USER" -d "$POSTGRES_DB" "$@"
    ' sh "$db_user" "$db_name" "$command" "$@"
}

query() {
    database psql -XAt -F '|' -v ON_ERROR_STOP=1 -c "$1" < /dev/null
}

prepare() {
    root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
    state=$root/.pcb-kartoteka
    env_file=$root/.env
    [ -f "$env_file" ] && [ ! -L "$env_file" ] && [ "$(stat -c '%a' "$env_file")" = 600 ] &&
        [ -d "$state" ] && [ ! -L "$state" ] && [ "$(stat -c '%a' "$state")" = 700 ] &&
        [ -f "$root/.env.example" ] && [ ! -L "$root/.env.example" ] &&
        [ -f "$root/compose.yaml" ] && [ ! -L "$root/compose.yaml" ] ||
        fail 'Не найдена защищённая конфигурация установленного выпуска.'
    project=$(setting COMPOSE_PROJECT_NAME) || fail 'Не указано имя проекта в защищённом .env.'
    case "$project" in ''|[!a-z0-9]*|*[!a-z0-9_-]*) fail 'Некорректное имя проекта Compose.' ;; esac
    case "$mode" in
        core)
            service=postgres volume_key=postgres_data prefix=pcb_backup
            data_table=projects history_table=alembic_version
            db_user=$(setting POSTGRES_USER) || fail 'Не настроен владелец каталога.'
            db_name=$(setting POSTGRES_DB) || fail 'Не настроена база каталога.'
            [ "$(setting DATABASE_TARGET_CONFIRMATION)" = "postgres:5432/$db_name" ] ||
                fail 'Цель каталога отличается от DATABASE_TARGET_CONFIRMATION.'
            history_query='SELECT version_num FROM public.alembic_version ORDER BY version_num'
            ;;
        activity)
            service=activity-db volume_key=activity_data prefix=activity_backup
            data_table=change_events history_table=activity_schema_migrations
            db_user=activity_owner db_name=activity
            history_query='SELECT version, checksum FROM public.activity_schema_migrations ORDER BY version'
            ;;
    esac
    case "$db_name" in postgres|template0|template1) fail 'Указана служебная база PostgreSQL.' ;; esac
    case "$db_user:$db_name" in *[!A-Za-z0-9_:]*) fail 'Некорректное имя базы или владельца PostgreSQL.' ;; esac
    mkdir -- "$state/lock" 2>/dev/null || fail 'В каталоге уже выполняется операция с установкой.'
    staging=
    trap cleanup EXIT
    trap 'exit 1' HUP INT TERM
    target=$(container_for "$service") || fail 'Не найден контейнер базы этого каталога установки.'
    volume=${project}_$volume_key
    mount=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/var/lib/postgresql/data"}}{{.Type}}:{{.Name}}:{{.RW}}{{end}}{{end}}' "$target")
    owner=$(docker volume inspect -f '{{index .Labels "com.docker.compose.project"}}:{{index .Labels "com.docker.compose.volume"}}' "$volume")
    [ "$mount" = "volume:$volume:true" ] && [ "$owner" = "$project:$volume_key" ] ||
        fail 'Контейнер не использует штатный том этого проекта Compose.'
    db_identity=$(query 'SELECT current_database(), current_user, pg_get_userbyid(datdba) FROM pg_database WHERE datname=current_database()' 2>/dev/null) ||
        fail 'Не удалось подтвердить подключение к базе установки.'
    [ "$db_identity" = "$db_name|$db_user|$db_user" ] || fail 'Фактическая база или владелец отличается от конфигурации.'
    expected_history=$(query "$history_query" 2>/dev/null) || fail 'Не удалось прочитать историю схемы этой базы.'
    case "$mode:$expected_history" in
        core:047_integration_write) ;;
        activity:*) [ -n "$expected_history" ] || fail 'История схемы Activity пуста.' ;;
        *) fail 'Схема каталога не соответствует этому выпуску.' ;;
    esac
}

check_archive() {
    docker exec -i "$target" pg_restore --list < "$archive" > "$staging/toc" 2>/dev/null || return 1
    for table in "$data_table" "$history_table"; do
        grep -Eq "^[0-9]+; [0-9]+ [0-9]+ TABLE public $table " "$staging/toc" || return 1
        grep -Eq "^[0-9]+; [0-9]+ [0-9]+ TABLE DATA public $table " "$staging/toc" || return 1
    done
    docker exec -i "$target" pg_restore --file=/dev/null < "$archive" 2>/dev/null || return 1
    docker exec -i "$target" pg_restore --data-only --schema=public --table="$history_table" --file=- \
        < "$archive" > "$staging/migrations.sql" 2>/dev/null || return 1
    awk -F '\t' -v table="$history_table" -v mode="$mode" '
        $0 ~ "^COPY public\\." table " \\(" { found++; reading=1; next }
        reading && $0 == "\\." { reading=0; next }
        reading { if (mode == "core") print $1; else print $1 "|" $2 }
        END { if (found != 1 || reading) exit 1 }
    ' "$staging/migrations.sql" > "$staging/migrations" || return 1
    archive_history=$(LC_ALL=C sort "$staging/migrations") || return 1
    [ "$archive_history" = "$expected_history" ]
}

backup() {
    prepare
    directory=$root/backups
    [ ! -L "$directory" ] || fail 'Папка backups должна находиться в каталоге установки.'
    mkdir -p -- "$directory"
    [ "$(stat -c '%a' "$directory")" = 700 ] || fail 'Ограничьте доступ к папке backups правами 0700.'
    staging=$(mktemp -d "$directory/.backup.XXXXXXXX")
    archive=$staging/archive.dump
    database pg_dump --format=custom < /dev/null > "$archive" 2>/dev/null || fail 'Не удалось выгрузить базу.'
    check_archive || fail 'Резервная копия неполная или не соответствует истории схемы.'
    output=$directory/${prefix}_$(date -u +%Y%m%d_%H%M%S)_$$.dump
    mv -- "$archive" "$output"
    retention=$(setting BACKUP_RETENTION_DAYS) || retention=14
    case "$retention" in ''|*[!0-9]*) retention=14 ;; esac
    find "$directory" -maxdepth 1 -type f -name "${prefix}_*.dump" -mtime "+$retention" -delete
    printf 'Резервная копия создана в %s\n' "$output"
}

if [ "${0##*/}" = backup.sh ]; then
    mode=core
    if [ "${1:-}" = --activity ]; then mode=activity; shift; fi
    [ "$#" -eq 0 ] || fail 'Использование: sh scripts/backup.sh'
    backup
fi
