#!/usr/bin/env bash
set -euo pipefail

scripts=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
inputs=$(cd "$JTROOT" && cd -- "$DE25_PLATFORM_INPUTS" && pwd)
exec "$scripts/make-hps-first-rbf.sh" "$1" "$2" "$inputs/u-boot-spl-dtb.hex"
