#!/bin/sh
set -eu
exec sh "$(dirname -- "$0")/restore.sh" --activity "$@"
