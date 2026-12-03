#!/bin/bash
set -e

license_file=/run/secrets/altera-license.dat
if [[ ! -e $license_file ]]; then
    exec bash "$@"
fi

license_bin=/opt/altera/25.3.1/qcore/linux64
port=$(awk '$1 == "SERVER" { sub(/\r$/, "", $4); print $4; exit }' "$license_file")
if [[ ! $port =~ ^[0-9]+$ ]]; then
    echo "Set a fixed port on the SERVER line of the Altera license file." >&2
    exit 1
fi
export LM_LICENSE_FILE="$port@127.0.0.1"

license_log=$(mktemp)
(cd "$license_bin" && exec ./lmgrd -z -c "$license_file" -l "$license_log") &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null || true; wait "$server_pid" 2>/dev/null || true; rm -f -- "$license_log"' EXIT

for ((attempt=0; attempt<30; attempt++)); do
    if ! kill -0 "$server_pid" 2>/dev/null; then
        break
    fi
    if status=$(timeout 3 "$license_bin/lmutil" lmstat -c "$LM_LICENSE_FILE" 2>/dev/null) &&
        grep -Eq '^[[:space:]]*alterad:[[:space:]]+UP([[:space:]]|$)' <<< "$status"; then
        echo "Altera license server ready on $LM_LICENSE_FILE"
        bash "$@"
        exit
    fi
    sleep 1
done

echo "Altera license server did not start. Check the mounted license and container NIC ID." >&2
exit 1
