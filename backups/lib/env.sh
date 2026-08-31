#!/usr/bin/env bash
# backups/lib/env.sh — read values out of a dotenv file WITHOUT sourcing it.
#
# Why not `set -a; source .env.prod`?
#   1. Values with unquoted shell metacharacters (*, $(), backticks, spaces)
#      get expanded or execute. A password containing `$(` is a command
#      injection into your backup script.
#   2. Keys that collide with bash built-ins abort the script under `set -e`.
#      UID is READONLY in bash — a .env.prod containing `UID=1000` kills the
#      whole run with "readonly variable". This is not hypothetical; it has
#      taken out a production backup schedule.
#
# get_env treats every value as an opaque string. Only the keys you ask for
# enter the environment.
get_env() {
  local key="$1" file="${2:-$ENV_FILE}"
  grep -E "^${key}=" "$file" 2>/dev/null | head -1 | cut -d= -f2- \
    | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/"
}
