#!/bin/sh
set -eu
exec sh "$(dirname -- "$0")/backup.sh" --activity "$@"
