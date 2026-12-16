#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: extract-hps-io-hash.sh FPGA_CONFIGURATION_FILE" >&2
    exit 2
fi

input=$1
if [[ ! -s $input ]]; then
    echo "FPGA configuration file is missing or empty: $input" >&2
    exit 1
fi

inspect_rbf() {
    if [[ -n ${QUARTUS_PFG:-} ]]; then
        "$QUARTUS_PFG" -i "$input"
        return
    fi
    if command -v quartus_pfg >/dev/null 2>&1; then
        quartus_pfg -i "$input"
        return
    fi
    echo "quartus_pfg is required to inspect the HPS I/O hash" >&2
    return 1
}

inspection=$(inspect_rbf 2>&1) || {
    printf '%s\n' "$inspection" >&2
    exit 1
}
hashes=$(printf '%s\n' "$inspection" |
    awk '/HPS IO hash: [0-9A-Fa-f]+$/ {print toupper($NF)}' | sort -u)
if [[ $(printf '%s\n' "$hashes" | grep -Ec '^[0-9A-F]{64}$') -ne 1 ]]; then
    echo "Unable to extract exactly one HPS I/O hash from $input" >&2
    exit 1
fi

printf '%s\n' "$hashes"
