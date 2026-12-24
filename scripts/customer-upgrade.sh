#!/bin/sh

published_source_project() {
    candidate_project=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' "$1") ||
        return 1
    [ -n "$candidate_project" ] || return 1
    source_backend=$(containers -a --filter "label=com.docker.compose.project=$candidate_project" \
        --filter label=com.docker.compose.service=backend) || return 1
    case "$source_backend" in ''|*[!0-9a-f]*) return 1 ;; esac
    source_image=$(docker inspect -f '{{.Config.Image}}' "$source_backend") || return 1
    # Exact backends from the published 0.9.2, 0.10.1 and 0.11.0 package models.
    case "$source_image" in
        *@sha256:1aabf7823f63e7a2f77b8bf1303f50966a22464057bdd5916cf14765e1633480|\
        *@sha256:8e09ae8f75bb6308feafe694a41689cbc33123b78fc01fef04c1e4cff26b8386|\
        *@sha256:22ed205040bce67d0893a8e8e3637b20e405cae3ef9705557a83ebeed775793f)
            printf '%s\n' "$candidate_project"
            ;;
        *) return 1 ;;
    esac
}

find_source() {
    if [ -n "$from" ]; then
        from=$(CDPATH= cd -- "$from" && pwd -P) ||
            fail 'Укажите существующий каталог предыдущей установки через --from.'
    fi
    all_postgres=$(containers -a --filter label=com.docker.compose.service=postgres) ||
        fail 'Не удалось найти исходную установку.'
    for candidate in $all_postgres; do
        location=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$candidate") ||
            fail 'Не удалось проверить каталог исходной установки.'
        [ -n "$location" ] && [ "$location" != "$root" ] &&
            [ -f "$location/.env" ] && [ -f "$location/compose.yaml" ] || continue
        [ -z "$from" ] || [ "$from" = "$location" ] || continue
        found_project=$(published_source_project "$candidate" 2>/dev/null) || continue
        [ -z "$source_postgres" ] ||
            fail 'Найдено несколько установок. Укажите её каталог через sh upgrade.sh --from КАТАЛОГ.'
        source_postgres=$candidate
        source_dir=$location
        old_project=$found_project
    done
    [ -n "$source_postgres" ] ||
        fail 'Установка из архива 0.9.2, 0.10.1 или 0.11.0 не найдена. Запустите предыдущий выпуск из его каталога и повторите обновление.'
    source_activity=$(containers -a --filter "label=com.docker.compose.project=$old_project" \
        --filter label=com.docker.compose.service=activity-db) || fail 'Не удалось определить исходную базу Activity.'
    case "$source_activity" in *[!0-9a-f]*) fail 'Найдено несколько баз Activity.' ;; esac
}

check_volume() {
    mount=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/var/lib/postgresql/data"}}{{.Type}}:{{.Name}}{{end}}{{end}}' "$1") ||
        return 1
    [ "$mount" = "volume:$2" ] && docker volume inspect "$2" >/dev/null 2>&1
}

source_ownership() {
    check_volume "$1" "${old_project}_$2" ||
        fail 'Не найден штатный том исходной установки. Используйте руководство по переносу.'
}

stop_writes() {
    old_running=$(containers --filter "label=com.docker.compose.project=$old_project") ||
        fail 'Не удалось определить работающие службы исходной установки.'
    for running in $old_running; do
        if [ "$running" = "$source_postgres" ] || [ "$running" = "$source_activity" ]; then
            old_running_databases="$old_running_databases $running"
        else
            old_running_services="$old_running_services $running"
        fi
    done
    restore_source=yes
    if [ -n "$old_running_services" ]; then
        docker stop $old_running_services >/dev/null 2>&1 ||
            fail 'Не удалось остановить запись в предыдущей установке.'
    fi
    for database in $source_postgres $source_activity; do
        case " $old_running_databases " in
            *" $database "*) ;;
            *)
                started_databases="$started_databases $database"
                docker start "$database" >/dev/null 2>&1 ||
                    fail 'Не удалось запустить исходный PostgreSQL для резервного копирования.'
                ;;
        esac
        wait_database "$database" || fail 'Исходный PostgreSQL не отвечает. Проверьте предыдущую установку.'
        writer_count=$(query "$database" "SELECT count(*) FROM pg_stat_activity WHERE backend_type='client backend' AND pid <> pg_backend_pid() AND datname=current_database()" 2>/dev/null) ||
            fail 'Не удалось проверить состояние подключений к исходной базе.'
        [ "$writer_count" = 0 ] ||
            fail 'К исходной базе ещё подключены клиенты. Завершите их работу и повторите обновление.'
    done
}

backup_db() {
    source_container=$1
    backup_prefix=$2
    dbcommand "$source_container" app pg_dump --format=custom < /dev/null > "$backup_prefix.dump" 2>/dev/null &&
        docker exec -i "$source_container" pg_restore --list < "$backup_prefix.dump" >/dev/null 2>&1 &&
        dbcommand "$source_container" roles pg_dumpall --roles-only < /dev/null > "$backup_prefix.roles.sql" 2>/dev/null ||
        fail 'Не удалось создать проверяемую резервную копию. Проверьте свободное место и доступность исходной базы.'
}

restore_db() {
    target_container=$1
    backup_prefix=$2
    expected_owner=$3
    target_owner=$(query "$target_container" 'SELECT quote_ident(current_user)' 2>/dev/null) ||
        fail 'Не удалось проверить владельца новой базы.'
    [ "$expected_owner" = "$target_owner" ] ||
        fail 'Владелец базы в старых настройках не соответствует исходной установке.'
    existing_objects=$(query "$target_container" "SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace" 2>/dev/null) ||
        fail 'Не удалось проверить целевую базу.'
    [ "$existing_objects" = 0 ] ||
        fail 'В целевой базе уже есть объекты. Исходная установка сохранена.'
    # The fresh cluster already has this superuser. Keep its ALTER ROLE
    # and every other role, including existing password hashes and grants.
    awk -v owner="$target_owner" '$0 != "CREATE ROLE " owner ";"' "$backup_prefix.roles.sql" > "$backup_prefix.import-roles.sql" ||
        fail 'Не удалось подготовить роли для восстановления.'
    dbcommand "$target_container" app psql -X --single-transaction -v ON_ERROR_STOP=1 \
        < "$backup_prefix.import-roles.sql" >/dev/null 2>&1 &&
        dbcommand "$target_container" app pg_restore --single-transaction --exit-on-error \
        < "$backup_prefix.dump" >/dev/null 2>&1 ||
        fail 'Не удалось восстановить резервную копию в отдельный том. Исходные тома сохранены.'
    rm -f -- "$backup_prefix.import-roles.sql"
}

resume_candidate() {
    core=$(compose ps -a -q postgres 2>/dev/null) || fail 'Не удалось определить подготовленную базу обновления.'
    target_activity=$(compose ps -a -q activity-db 2>/dev/null) ||
        fail 'Не удалось определить подготовленную базу Activity.'
    [ -n "$core" ] && [ -n "$target_activity" ] &&
        check_volume "$core" "${project}_postgres_data" &&
        check_volume "$target_activity" "${project}_activity_data" ||
        fail 'Не найдены подготовленные базы обновления. Используйте сохранённую резервную копию.'
    docker start "$core" "$target_activity" >/dev/null 2>&1 &&
        wait_database "$core" && wait_database "$target_activity" ||
        fail 'Подготовленные базы не отвечают. Используйте руководство по восстановлению.'
    [ "$(revision "$core" 2>/dev/null)" = "$expected_revision" ] ||
        fail 'Подготовленная база не достигла нужной схемы. Используйте сохранённую резервную копию.'
}

upgrade_install() {
    if [ -e "$env_file" ]; then
        upgrade_mode=$(read_setting PCB_CUSTOMER_MODE 2>/dev/null) ||
            fail 'Распакуйте новый выпуск в отдельный каталог и запустите обновление из него.'
        [ "$upgrade_mode" = upgrade ] || fail 'Этот каталог уже занят отдельной установкой.'
        project=$(read_setting COMPOSE_PROJECT_NAME) || fail 'Не удалось прочитать имя проекта обновления.'
        check_local_project
        resume_candidate
        ok 'Подготовка конфигурации'
        compose_validate_pull
        ok 'Загрузка компонентов'
        prepare_application
    else
        find_source
        lock_path=$source_dir/.pcb-kartoteka-upgrade-lock
        mkdir -- "$lock_path" 2>/dev/null ||
            fail 'Для предыдущей установки уже выполняется обновление или её каталог закрыт для записи.'
        source_lock=$lock_path
        marker=$source_dir/.pcb-kartoteka-upgraded
        [ ! -e "$marker" ] && [ ! -L "$marker" ] ||
            fail 'Эта установка уже перенесена. Повторите sh upgrade.sh из каталога выполненного обновления.'
        source_ownership "$source_postgres" postgres_data
        activity=new
        if [ -n "$source_activity" ]; then
            source_ownership "$source_activity" activity_data
            activity=existing
        elif docker volume inspect "${old_project}_activity_data" >/dev/null 2>&1; then
            fail 'Найден старый том Activity без контейнера. Запустите Activity предыдущего выпуска перед обновлением.'
        fi
        staging=$(mktemp -d "$state/upgrade.XXXXXXXX") ||
            fail 'Не удалось подготовить каталог резервной копии.'
        # A failed attempt cannot be mistaken for an empty target on a retry.
        suffix=$(basename -- "$staging" | tr '[:upper:]' '[:lower:]' | cut -d. -f2)
        project=pcb-kartoteka-$suffix
        empty_project || fail 'Целевое имя проекта уже занято.'
        trial_project=$project
        cp -- "$source_dir/.env" "$staging/source.env" || fail 'Не удалось сохранить исходные настройки.'
        env_file=$staging/candidate.env
        { cat "$template"; printf '\000'; cat "$staging/source.env"; } |
            private_config upgrade "$project" "$activity" > "$env_file" ||
            fail 'Не удалось перенести настройки предыдущего выпуска.'
        ok 'Подготовка конфигурации'
        compose_validate_pull
        ok 'Загрузка компонентов'
        printf 'Создание резервной копии, приложение временно недоступно…\n'
        stop_writes
        old_revision=$(revision "$source_postgres" 2>/dev/null) ||
            fail 'В исходной базе отсутствует завершённая схема PCB Kartoteka.'
        case "$old_revision" in
            042_shared_assembly_boards|046_integration_audit_retention|047_integration_write) ;;
            *) fail 'Поддерживается обновление опубликованных версий 0.9.2, 0.10.1 и 0.11.0.' ;;
        esac
        owner=$(query "$source_postgres" 'SELECT quote_ident(current_user)' 2>/dev/null) ||
            fail 'Не удалось проверить владельца исходной базы.'
        backup_db "$source_postgres" "$staging/core"
        if [ "$activity" = existing ]; then
            activity_owner=$(query "$source_activity" 'SELECT quote_ident(current_user)' 2>/dev/null) ||
                fail 'Не удалось проверить владельца исходной базы Activity.'
            backup_db "$source_activity" "$staging/activity"
        fi
        docker stop $source_postgres $source_activity >/dev/null 2>&1 ||
            fail 'Не удалось остановить исходные базы после резервного копирования.'
        printf 'Резервная копия сохранена в %s\n' "$staging"
        printf 'source_project=%s\ncandidate_project=%s\nsource_directory=%s\nsource_revision=%s\n' \
            "$old_project" "$project" "$source_dir" "$old_revision" > "$staging/recovery.txt"
        compose up -d --pull missing --wait --wait-timeout 120 postgres activity-db >/dev/null 2>&1 ||
            fail 'Не удалось запустить отдельный PostgreSQL для восстановления.'
        core=$(compose ps -q postgres 2>/dev/null) || fail 'Не удалось определить целевую базу.'
        restore_db "$core" "$staging/core" "$owner"
        [ "$(revision "$core" 2>/dev/null)" = "$old_revision" ] ||
            fail 'Восстановленная база не совпадает с версией исходной схемы.'
        if [ "$activity" = existing ]; then
            target_activity=$(compose ps -q activity-db 2>/dev/null) || fail 'Не удалось определить новую базу Activity.'
            restore_db "$target_activity" "$staging/activity" "$activity_owner"
        fi
        prepare_application
        # Once the new gateway can accept writes, a retry works on exactly this
        # database. Returning to the original volumes then requires recovery.
        printf '%s\n' "$root" > "$source_lock/destination" || fail 'Не удалось сохранить путь переноса.'
        ln "$source_lock/destination" "$marker" || fail 'Не удалось закрепить перенос исходной установки.'
        rm -f "$source_lock/destination"
        restore_source=no
        if ! ln -- "$env_file" "$root/.env"; then
            rm -f "$marker"
            restore_source=yes
            fail 'Не удалось сохранить настройки обновления.'
        fi
        env_file=$root/.env
    fi
    start_gateway
    url=$(read_setting PUBLIC_BASE_URL) || fail 'Не удалось прочитать адрес приложения.'
    printf '\nКартотека успешно обновлена.\n\nАдрес: %s\nИспользуйте прежнюю учётную запись.\n' "$url"
}
