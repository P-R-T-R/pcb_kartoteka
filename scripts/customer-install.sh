#!/bin/sh
set -eu
umask 077

mode=$1
shift
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$root"
state=$root/.pcb-kartoteka
template=$root/.env.example
compose_file=$root/compose.yaml
env_file=$root/.env
expected_revision=047_integration_write
restore_source=no
source_lock=
project_lock=
source_postgres=
source_activity=
trial_project=
old_running_databases=
old_running_services=
started_databases=

fail() {
    printf '\nОшибка. %s\n' "$1" >&2
    exit 1
}

ok() {
    printf '%s — OK\n' "$1"
}

compose() (
    # Ambient overrides must not swap release images, databases or credentials.
    for key in $(sed -n 's/^\([A-Z][A-Z0-9_]*\)=.*/\1/p' "$template"); do
        unset "$key"
    done
    unset COMPOSE_FILE COMPOSE_PROJECT_NAME COMPOSE_ENV_FILES COMPOSE_PROFILES COMPOSE_DISABLE_ENV_FILE
    unset COMPOSE_REMOVE_ORPHANS COMPOSE_IGNORE_ORPHANS COMPOSE_COMPATIBILITY DOCKER_DEFAULT_PLATFORM
    docker compose --project-directory "$root" --env-file "$env_file" -p "$project" -f "$compose_file" "$@"
)

private_config() {
    docker run --rm -i --network none --read-only --cap-drop ALL \
        --security-opt no-new-privileges --entrypoint python "$backend_image" \
        -c "$(cat "$root/scripts/customer-config.py")" "$@"
}

read_setting() {
    private_config get "$1" < "$env_file"
}

cleanup() {
    result=$?
    trap - EXIT
    if [ "$restore_source" = yes ]; then
        # Candidate traffic cannot reach the gateway before this protection is released.
        if [ -n "$trial_project" ]; then
            compose stop >/dev/null 2>&1 || :
        fi
        if [ -n "$old_running_databases" ]; then
            docker start $old_running_databases >/dev/null 2>&1 ||
                printf 'Не удалось снова запустить исходные базы. Запустите предыдущую установку из её каталога.\n' >&2
        fi
        if [ -n "$old_running_services" ]; then
            docker start $old_running_services >/dev/null 2>&1 ||
                printf 'Не удалось снова запустить исходные службы. Запустите предыдущую установку из её каталога.\n' >&2
        fi
        if [ -n "$started_databases" ]; then
            docker stop $started_databases >/dev/null 2>&1 || :
        fi
    fi
    if [ -n "$source_lock" ]; then
        rmdir -- "$source_lock" 2>/dev/null || :
    fi
    if [ -n "$project_lock" ]; then
        docker rm "$project_lock" >/dev/null 2>&1 || :
    fi
    rmdir -- "$state/lock" 2>/dev/null || :
    exit "$result"
}

usage() {
    if [ "$mode" = fresh ]; then
        printf '%s\n' 'Использование: sh install.sh [--url АДРЕС] [--bind IPv4] [--port ПОРТ] [--project ИМЯ]'
    else
        printf '%s\n' 'Использование: sh upgrade.sh [--from КАТАЛОГ_ПРЕДЫДУЩЕЙ_УСТАНОВКИ]'
    fi
}

url=
bind_ip=
port=
requested_project=
from=
while [ "$#" -gt 0 ]; do
    if [ "$1" = --help ] || [ "$1" = -h ]; then
        usage
        exit 0
    fi
    [ "$#" -gt 1 ] && [ -n "$2" ] || fail 'Для параметра требуется значение. Смотрите --help.'
    case "$mode:$1" in
        fresh:--url) url=$2 ;;
        fresh:--bind) bind_ip=$2 ;;
        fresh:--port) port=$2 ;;
        fresh:--project) requested_project=$2 ;;
        upgrade:--from) from=$2 ;;
        *) fail 'Неизвестный параметр. Смотрите --help.' ;;
    esac
    shift 2
done

[ -f "$template" ] && [ -f "$compose_file" ] && [ -f "$root/scripts/customer-config.py" ] ||
    fail 'Распакуйте полный архив выпуска в отдельный каталог.'
version=$(sed -n 's/^APP_VERSION=\([0-9][0-9.]*\)$/\1/p' "$template")
[ -n "$version" ] || fail 'В архиве отсутствует версия выпуска. Распакуйте архив заново.'
printf 'PCB Kartoteka %s\n\n' "$version"

docker compose version >/dev/null 2>&1 || fail 'Установите Docker Engine с плагином Docker Compose.'
platform=$(docker version --format '{{.Server.Os}}/{{.Server.Arch}}' 2>/dev/null) ||
    fail 'Запустите Docker Engine и проверьте доступ текущего пользователя к Docker.'
[ "$platform" = linux/amd64 ] || fail 'Для этого выпуска нужен Docker Engine Linux/amd64.'
[ ! -L "$state" ] && [ ! -L "$env_file" ] || fail 'Для настроек и резервных копий нужен обычный каталог установки.'
mkdir -p -- "$state" || fail 'Дайте текущему пользователю права записи в каталог установки.'
chmod 700 -- "$state" || fail 'Не удалось ограничить доступ к каталогу настроек.'
mkdir -- "$state/lock" 2>/dev/null || fail "Установка уже выполняется или осталось блокирование $state/lock."
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

# Only these non-secret, shipped files are bind-mounted into non-root services.
for asset in scripts/bootstrap-app-role.sh scripts/bootstrap-audit-role.sh \
    scripts/bootstrap-core-role.sh scripts/bootstrap-activity-role.sh nginx/app.conf; do
    [ -f "$asset" ] && [ ! -L "$asset" ] && chmod 644 "$asset" ||
        fail 'Не удалось подготовить файлы запуска. Распакуйте ZIP в доступный для записи каталог.'
done
project=${requested_project:-pcb-kartoteka}
case "$project" in ''|[!a-z0-9]*|*[!a-z0-9_-]*) fail 'Укажите допустимое имя проекта Compose.' ;; esac
bootstrap_env=$(mktemp "$state/template.XXXXXXXX") || fail 'Не удалось подготовить профиль выпуска.'
sed 's/^\([A-Z][A-Z0-9_]*\)=$/\1=installer_placeholder/' "$template" > "$bootstrap_env"
env_file=$bootstrap_env
rendered=$(compose config backend 2>/dev/null) ||
    fail 'Не удалось прочитать конфигурацию выпуска. Проверьте версию Docker Compose.'
rm -f -- "$bootstrap_env"
# Compose includes dependency images even when config --images specifies backend.
backend_image=$(printf '%s\n' "$rendered" | awk '
    /^  backend:$/ { backend = 1; next }
    /^  [^ ]/ { backend = 0 }
    backend && /^    image: / { print $2 }')
case "$backend_image" in
    *@sha256:*) ;;
    *) fail 'В конфигурации отсутствует закреплённый образ приложения.' ;;
esac
digest=${backend_image##*@sha256:}
case "$digest" in *[!0-9a-f]*|'') fail 'Некорректный идентификатор образа выпуска.' ;; esac
[ "${#digest}" -eq 64 ] || fail 'Некорректный идентификатор образа выпуска.'
if ! docker image inspect "$backend_image" >/dev/null 2>&1; then
    docker pull "$backend_image" >/dev/null 2>&1 ||
        fail 'Не удалось загрузить образ приложения. Проверьте доступ Docker к публичному реестру.'
fi
env_file=$root/.env

containers() {
    docker ps "$@" --format '{{.ID}}' --no-trunc
}

empty_project() {
    matching_containers=$(containers -a --filter "label=com.docker.compose.project=$project") || return 1
    matching_volumes=$(docker volume ls -q --filter "label=com.docker.compose.project=$project") || return 1
    [ -z "$matching_containers$matching_volumes" ] || return 1
    for volume in "${project}_postgres_data" "${project}_activity_data"; do
        if docker volume inspect "$volume" >/dev/null 2>&1; then
            return 1
        fi
    done
}

lock_project() {
    case "$project" in ''|[!a-z0-9]*|*[!a-z0-9_-]*) fail 'Укажите допустимое имя проекта Compose.' ;; esac
    # A Docker name is claimed atomically across different installation folders
    # on the same engine, without creating an application service or volume.
    project_lock=$(docker create --name "$project-pcb-install-lock" --network none \
        --read-only --entrypoint python "$backend_image" -V 2>/dev/null) ||
        fail 'Для этого проекта уже идёт установка или Docker не смог создать блокирование.'
}

check_local_project() {
    candidates=$(containers -a --filter "label=com.docker.compose.project=$project") ||
        fail 'Не удалось определить контейнеры проекта.'
    for candidate in $candidates; do
        location=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$candidate") ||
            fail 'Не удалось проверить каталог контейнера проекта.'
        [ "$location" = "$root" ] || fail 'Это имя проекта уже используется другой установкой.'
    done
}

dbcommand() {
    container=$1
    database_mode=$2
    command=$3
    shift 3
    docker exec -i "$container" sh -ec '
        export PGPASSWORD="$POSTGRES_PASSWORD"
        database_mode=$1 command=$2
        shift 2
        if [ "$database_mode" = app ]; then
            set -- -d "$POSTGRES_DB" "$@"
        fi
        exec "$command" -h 127.0.0.1 -w -U "$POSTGRES_USER" "$@"
    ' sh "$database_mode" "$command" "$@"
}

query() {
    dbcommand "$1" app psql -XAt -v ON_ERROR_STOP=1 -c "$2" < /dev/null
}

revision() {
    query "$1" 'SELECT version_num FROM public.alembic_version'
}

wait_database() {
    retries=60
    while ! query "$1" 'SELECT 1' >/dev/null 2>&1; do
        retries=$((retries - 1))
        [ "$retries" -gt 0 ] || return 1
        sleep 1
    done
}

compose_validate_pull() {
    compose config --quiet >/dev/null 2>&1 ||
        fail 'Конфигурация Compose недействительна. Проверьте настройки и версию Docker Compose.'
    compose pull --policy missing >/dev/null 2>&1 ||
        fail 'Не удалось загрузить компоненты. Проверьте сеть Docker, доступ к реестру и свободное место.'
}

prepare_application() {
    compose up -d --pull missing --wait --wait-timeout 300 backend frontend activity-service audit-maintenance >/dev/null 2>&1 ||
        fail 'Не удалось подготовить базу или запустить внутренние службы. Проверьте место на диске и руководство по восстановлению.'
    core=$(compose ps -q postgres 2>/dev/null) || fail 'Не удалось определить базу приложения.'
    current_revision=$(revision "$core" 2>/dev/null) || fail 'Не удалось подтвердить миграцию базы приложения.'
    [ "$current_revision" = "$expected_revision" ] || fail 'База приложения не достигла схемы текущего выпуска.'
    ok 'Подготовка базы данных'
}

start_gateway() {
    compose up -d --pull missing --no-deps --wait --wait-timeout 180 gateway >/dev/null 2>&1 ||
        fail 'Шлюз не готов. Проверьте доступность указанного IP и порта на сервере и повторите ту же команду.'
    ok 'Запуск приложения'
}

volume_identity() {
    docker info --format '{{.ID}}' 2>/dev/null || return 1
    for volume in postgres_data activity_data; do
        identity=$(docker volume inspect --format '{{index .Labels "com.docker.compose.project"}} {{index .Labels "com.docker.compose.volume"}} {{.CreatedAt}}' \
            "${project}_$volume" 2>/dev/null) || return 1
        case "$identity" in "$project $volume "*) printf '%s\n' "$identity" ;; *) return 1 ;; esac
    done
}

fresh_install() {
    if [ -e "$env_file" ]; then
        current_mode=$(read_setting PCB_CUSTOMER_MODE 2>/dev/null) ||
            fail 'В каталоге есть прежняя установка. Распакуйте новый выпуск отдельно и запустите sh upgrade.sh.'
        [ "$current_mode" = fresh ] || fail 'Эта установка создана обновлением. Для повтора запустите sh upgrade.sh.'
        project=$(read_setting COMPOSE_PROJECT_NAME) || fail 'Не удалось прочитать имя проекта.'
        lock_project
        check_local_project
        if [ -e "$state/installed" ]; then
            identity=$(volume_identity) && [ "$identity" = "$(cat "$state/installed")" ] ||
                fail 'Изменился Docker-сервер или отсутствуют исходные тома. Проверьте подключение и резервную копию.'
        fi
        existing_url=$(read_setting PUBLIC_BASE_URL) || fail 'Не удалось прочитать адрес приложения.'
        if [ -n "$url" ]; then
            requested_url=$(private_config origin "$url" < /dev/null) || fail 'Укажите действующий адрес приложения.'
            [ "$requested_url" = "$existing_url" ] ||
                fail 'Адрес действующей установки уже сохранён. Повторите команду без параметров.'
        fi
        if [ -n "$bind_ip" ] && [ "$bind_ip" != "$(read_setting BIND_IP)" ]; then
            fail 'IP действующей установки уже сохранён.'
        fi
        if [ -n "$port" ] && [ "$port" != "$(read_setting HTTP_PORT)" ]; then
            fail 'Порт действующей установки уже сохранён.'
        fi
        if [ -n "$requested_project" ] && [ "$requested_project" != "$project" ]; then
            fail 'Имя действующей установки уже сохранено.'
        fi
        url=$existing_url
    else
        lock_project
        empty_project ||
            fail 'Найдены контейнеры или тома с этим именем. Для существующей установки используйте sh upgrade.sh.'
        if [ -z "$url" ]; then
            printf 'Адрес приложения [http://127.0.0.1:18003]: '
            IFS= read -r url || :
            url=${url:-http://127.0.0.1:18003}
        fi
        generated=$(mktemp "$state/install-env.XXXXXXXX") || fail 'Не удалось создать файл настроек.'
        if ! private_config fresh "$project" "$url" "$bind_ip" "$port" < "$template" > "$generated"; then
            rm -f -- "$generated"
            fail 'Проверьте адрес приложения и параметры запуска.'
        fi
        ln -- "$generated" "$env_file" || fail 'Не удалось сохранить настройки .env.'
        rm -f -- "$generated"
        url=$(read_setting PUBLIC_BASE_URL) || fail 'Не удалось прочитать адрес приложения.'
    fi

    password_file=$state/initial-admin-password
    if [ ! -e "$password_file" ] && [ ! -e "$state/installed" ]; then
        secret=$(mktemp "$state/initial-password.XXXXXXXX") || fail 'Не удалось подготовить файл начального пароля.'
        if ! read_setting ADMIN_PASSWORD > "$secret" 2>/dev/null; then
            rm -f -- "$secret"
            fail 'Не удалось сохранить начальный пароль. Настройки .env сохранены.'
        fi
        ln -- "$secret" "$password_file" || fail 'Не удалось сохранить файл начального пароля.'
        rm -f -- "$secret"
    fi
    ok 'Подготовка конфигурации'
    compose_validate_pull
    ok 'Загрузка компонентов'
    prepare_application
    volume_identity > "$state/volumes.tmp" || fail 'Не удалось подтвердить оба тома установки.'
    mv -f "$state/volumes.tmp" "$state/installed"
    start_gateway
    printf '\nКартотека успешно установлена.\n\nАдрес: %s\nПользователь: %s\n' "$url" "$(read_setting ADMIN_USER)"
    if [ -f "$password_file" ]; then
        printf 'Начальный пароль сохранён в закрытом файле %s\n' "$password_file"
        printf 'Прочитайте его на сервере и смените пароль после первого входа.\n'
    fi
}

if [ "$mode" = fresh ]; then
    fresh_install
    exit 0
fi

. "$root/scripts/customer-upgrade.sh"
upgrade_install
