"""Initialize a new installation in the current package directory (Python 3)."""
import os
from pathlib import Path
import secrets


def main():
    root = Path(__file__).resolve().parents[1]
    template = (root / ".env.example").read_text(encoding="utf-8")
    keys = ("POSTGRES_PASSWORD", "SECRET_KEY", "JWT_SECRET", "INTEGRATION_API_PEPPER",
            "AUDIT_DB_PASSWORD", "CORE_RUNTIME_PASSWORD", "ADMIN_PASSWORD", "ACTIVITY_DB_PASSWORD",
            "ACTIVITY_CORE_DB_PASSWORD", "ACTIVITY_RUNTIME_PASSWORD")
    values = {key: secrets.token_hex(32) for key in keys}
    lines = []
    for line in template.splitlines():
        key, sep, value = line.partition("=")
        if key in values:
            value = values[key]
        elif key == "DATABASE_URL":
            value = value.replace("CHANGE_ME_URL_SAFE_DATABASE_PASSWORD", values["POSTGRES_PASSWORD"])
        lines.append(key + sep + value)
    data = "\n".join(lines) + "\n"
    if "CHANGE_ME" in data:
        raise SystemExit("Unresolved configuration placeholder")
    fd = os.open(root / ".env", os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as dest:
        dest.write(data)
    print("Created private .env. Save it in your company secret store before starting.")


if __name__ == "__main__":
    main()
