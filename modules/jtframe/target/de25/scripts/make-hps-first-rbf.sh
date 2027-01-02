#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 3 || $# -gt 4 ]]; then
    echo "Usage: make-hps-first-rbf.sh INPUT.sof RUNTIME.rbf HPS_BOOTLOADER.hex [PHASE_PREFIX]" >&2
    exit 2
fi

input_sof=$1
runtime_rbf=$2
hps_bootloader=$3
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
phase_prefix=${4:-${runtime_rbf%.rbf}_HPS_FIRST}
phase1_rbf=$phase_prefix.hps.rbf
phase2_rbf=$phase_prefix.core.rbf
legacy_jtag_sof=$phase_prefix.jtag.sof
compatibility_file=$runtime_rbf.hps-io-hash
digest_file=$runtime_rbf.sha256

for input in "$input_sof" "$hps_bootloader"; do
    if [[ ! -f $input ]]; then
        echo "HPS-first input not found: $input" >&2
        exit 1
    fi
done

mkdir -p "$(dirname "$runtime_rbf")"
rm -f "$phase1_rbf" "$phase2_rbf" "$phase_prefix.rbf" "$legacy_jtag_sof"
# Agilex 5 HPS-first configuration is a two-phase transaction. The initial
# JTAG image is the split phase-1 *.hps.rbf containing the HPS I/O shell and
# SPL. Linux loads the matching phase-2 core RBF after the HPS has booted.
# A SOF with an embedded SPL is not a substitute for the phase-1 RBF.
quartus_pfg -c "$input_sof" "$phase_prefix.rbf" \
    -o "hps_path=$hps_bootloader" -o hps=1
test -s "$phase1_rbf"
test -s "$phase2_rbf"

hps_io_hash=$("$script_dir/extract-hps-io-hash.sh" "$phase2_rbf")
if [[ -n ${DE25_EXPECTED_HPS_IO_HASH_FILE:-} ]]; then
    expected_hash=$(tr -d '[:space:]' <"$DE25_EXPECTED_HPS_IO_HASH_FILE" | tr '[:lower:]' '[:upper:]')
    if [[ "$hps_io_hash" != "$expected_hash" ]]; then
        printf 'DE25 HPS I/O hash mismatch.\n  Expected:  %s\n  Generated: %s\n' "$expected_hash" "$hps_io_hash" >&2
        exit 1
    fi
fi
install -m 0644 "$phase2_rbf" "$runtime_rbf"
printf '%s\n' "$hps_io_hash" >"$compatibility_file"
if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$runtime_rbf" | awk '{print $1}' >"$digest_file"
else
    shasum -a 256 "$runtime_rbf" | awk '{print $1}' >"$digest_file"
fi

echo "HPS-first phase 1: $phase1_rbf"
echo "Runtime core phase 2: $runtime_rbf"
echo "JTAG cold-boot image: $phase1_rbf"
echo "Runtime HPS I/O hash: $hps_io_hash"
echo "Runtime core SHA-256: $(<"$digest_file")"
