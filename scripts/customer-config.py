"""Configure the customer package using Python in its pinned backend image."""

import io
import ipaddress
import re
import secrets
import sys
from urllib.parse import urlsplit

from dotenv.parser import parse_stream


SECRET_KEYS = (
    "POSTGRES_PASSWORD", "SECRET_KEY", "JWT_SECRET", "INTEGRATION_API_PEPPER",
    "AUDIT_DB_PASSWORD", "CORE_RUNTIME_PASSWORD", "ADMIN_PASSWORD", "ACTIVITY_DB_PASSWORD",
    "ACTIVITY_CORE_DB_PASSWORD", "ACTIVITY_RUNTIME_PASSWORD",
)
ORIGINAL_SECRETS = ("POSTGRES_PASSWORD", "SECRET_KEY", "JWT_SECRET", "ADMIN_PASSWORD")
ACTIVITY_SECRETS = ("ACTIVITY_DB_PASSWORD", "ACTIVITY_CORE_DB_PASSWORD", "ACTIVITY_RUNTIME_PASSWORD")


class ConfigurationError(Exception):
    pass


def parse(text):
    bindings = list(parse_stream(io.StringIO(text.lstrip("\ufeff"))))
    if any(entry.error for entry in bindings):
        raise ConfigurationError("Проверьте синтаксис файла настроек Compose .env.")
    return bindings, {entry.key: entry.value for entry in bindings if entry.key is not None}


def configured(value):
    return bool(value and not value.startswith("CHANGE_ME"))


def check_project(project):
    if not re.fullmatch(r"[a-z0-9][a-z0-9_-]*", project):
        raise ConfigurationError("Имя проекта Compose должно содержать строчные латинские буквы и цифры.")


def network(url, bind_override, port_override):
    invalid = ConfigurationError("Укажите адрес вида http://192.168.1.20:18003 или https://pcb.example.org.")
    if not re.fullmatch(r"https?://[A-Za-z0-9.:-]+/?", url):
        raise invalid
    try:
        address = urlsplit(url)
        hostname, port = address.hostname, address.port
        if not hostname or port == 0 or address.netloc.endswith(":"):
            raise invalid
        if re.fullmatch(r"[\d.]+", hostname):
            bind = str(ipaddress.IPv4Address(hostname))
            if bind == "0.0.0.0":
                raise invalid
        elif not all(re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", label)
                     for label in hostname.split(".")):
            raise invalid
        else:
            bind = "127.0.0.1" if hostname == "localhost" else "0.0.0.0"
        origin = f"{address.scheme}://{hostname}"
        if port and port != {"http": 80, "https": 443}[address.scheme]:
            origin += f":{port}"
        bind = "127.0.0.1" if address.scheme == "https" else bind
        if bind_override:
            bind = str(ipaddress.IPv4Address(bind_override))
        local_port = 18003 if address.scheme == "https" else port or 80
        if port_override:
            if not re.fullmatch(r"[0-9]{1,5}", port_override) or not 1 <= int(port_override) <= 65535:
                raise ConfigurationError("Укажите порт шлюза от 1 до 65535.")
            local_port = int(port_override)
    except ValueError:
        raise invalid from None
    return dict(PUBLIC_BASE_URL=origin, CORS_ORIGINS=origin, BIND_IP=bind, HTTP_PORT=str(local_port))


def render(bindings, settings, discard=()):
    result = []
    replaced = set()
    for entry in bindings:
        key = entry.key
        if key in discard:
            continue
        if key in settings:
            if key not in replaced:
                result.append(f"{key}={settings[key]}\n")
                replaced.add(key)
        else:
            result.append(entry.original.string)
    text = "".join(result)
    if not text.endswith("\n"):
        text += "\n"
    return text + "".join(f"{key}={value}\n" for key, value in settings.items() if key not in replaced)


def fresh(project, url, bind, port, template):
    check_project(project)
    bindings, defaults = parse(template)
    settings = network(url, bind, port)
    settings.update({key: secrets.token_hex(32) for key in SECRET_KEYS})
    settings.update(COMPOSE_PROJECT_NAME=project, PCB_CUSTOMER_MODE="fresh")
    settings["DATABASE_URL"] = defaults["DATABASE_URL"].replace(
        defaults["POSTGRES_PASSWORD"], settings["POSTGRES_PASSWORD"]
    )
    return render(bindings, settings)


def upgraded(project, activity, template, existing):
    check_project(project)
    _, defaults = parse(template)
    bindings, old = parse(existing)
    required = (*ORIGINAL_SECRETS, "POSTGRES_DB", "POSTGRES_USER", "DATABASE_URL",
                "DATABASE_TARGET_CONFIRMATION", "ADMIN_USER", "CORS_ORIGINS")
    if not all(configured(old.get(key)) for key in required):
        raise ConfigurationError("В старом .env отсутствуют обязательные настройки действующей установки.")
    if activity == "existing" and not all(configured(old.get(key)) for key in ACTIVITY_SECRETS):
        raise ConfigurationError("В старом .env отсутствуют действующие настройки Activity.")
    if old.get("APP_VERSION") != "0.9.2" and not all(
        configured(old.get(key)) for key in ("INTEGRATION_API_PEPPER", "AUDIT_DB_PASSWORD", "CORE_RUNTIME_PASSWORD")
    ):
        raise ConfigurationError("В старом .env отсутствуют действующие настройки Integration API.")
    settings = {key: secrets.token_hex(32) for key in SECRET_KEYS if not configured(old.get(key))}
    for key in ("PUBLIC_BASE_URL", "BIND_IP", "HTTP_PORT"):
        if not configured(old.get(key)):
            if key == "PUBLIC_BASE_URL":
                # The published 0.9.2 package allowed a single exact CORS origin.
                origin = old["CORS_ORIGINS"]
                settings[key] = network(origin, "", "")[key]
            else:
                settings[key] = ("127.0.0.1" if key == "BIND_IP" and old.get("APP_VERSION") == "0.9.2"
                                 else defaults[key])
    settings.update(APP_VERSION=defaults["APP_VERSION"], COMPOSE_PROJECT_NAME=project,
                    PCB_CUSTOMER_MODE="upgrade")
    obsolete = ("COMPOSE_FILE", "COMPOSE_ENV_FILES", "COMPOSE_PROFILES")
    return render(bindings, settings, obsolete)


def main(args):
    operation, *params = args
    if operation == "fresh":
        return fresh(*params, sys.stdin.read())
    if operation == "upgrade":
        template, existing = sys.stdin.read().split("\0", 1)
        return upgraded(*params, template, existing)
    if operation == "origin":
        url, = params
        return network(url, "", "")["PUBLIC_BASE_URL"] + "\n"
    if operation == "get":
        _, values = parse(sys.stdin.read())
        key, = params
        value = values.get(key)
        if not value or "\n" in value or "\r" in value:
            raise ConfigurationError("В .env отсутствует действующая обязательная настройка.")
        return value + "\n"
    raise ConfigurationError("Неизвестная операция настройки.")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", newline="\n")
    sys.stderr.reconfigure(encoding="utf-8")
    try:
        sys.stdout.write(main(sys.argv[1:]))
    except ConfigurationError as exc:
        sys.exit(str(exc))
    except (TypeError, ValueError, KeyError):
        sys.exit("Проверьте настройки и целостность архива выпуска.")
