#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
exec sh "$root/scripts/customer-install.sh" upgrade "$@"
