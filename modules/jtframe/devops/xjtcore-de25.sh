#!/bin/bash
set -eo pipefail

if [[ $# -lt 1 || $# -gt 2 || ! $1 =~ ^[a-z0-9_]+$ ]]; then
    echo "Usage: $0 CORE [--nodbg|--debug]" >&2
    exit 2
fi
core=$1
options=()
case ${2:---nodbg} in
    --nodbg) options=(--nodbg) ;;
    --debug) ;;
    *) echo "Expected --nodbg or --debug" >&2; exit 2 ;;
esac
: "${DE25_PLATFORM_INPUTS:?Set DE25_PLATFORM_INPUTS to the mounted DE25 board inputs}"
inputs=$(cd -- "$DE25_PLATFORM_INPUTS" && pwd)
scripts=$(cd -- "$(dirname "$0")/../target/de25/scripts" && pwd)
ghrd=${DE25_GHRD:-$inputs/terasic-ghrd}

# Keep the imported HPS partition and its GHRD component declaration matched.
export DE25_HPS_PARTITION_MODE=reuse
export DE25_HPS_PARTITION_QDB=$inputs/de25_mister_hps_fdcd_synth.qdb
export DE25_EXPECTED_HPS_IO_HASH_FILE=$inputs/menu_v2.rbf.hps-io-hash
for file in "$DE25_HPS_PARTITION_QDB" "$DE25_EXPECTED_HPS_IO_HASH_FILE" \
            "$inputs/u-boot-spl-dtb.hex" "$ghrd/qsys_top.qsys" \
            "$scripts/check-timing-summary.sh" "$scripts/make-hps-first-rbf.sh" \
            "$scripts/extract-hps-io-hash.sh"; do
    if [[ ! -s $file ]]; then
        echo "Missing DE25 build input: $file" >&2
        exit 1
    fi
done

cd /jtcores
git config --global --add safe.directory /jtcores
if [[ ${JTROOT:-} != /jtcores || ${CORES:-} != /jtcores/cores ]]; then
    source modules/jtframe/bin/setprj.sh >/dev/null
fi

work=$(mktemp -d)
if [[ ${DE25_KEEP_WORK:-0} == 1 ]]; then
    echo "DE25 Quartus work directory: $work"
else
    trap 'rm -rf -- "$work"' EXIT
fi
project_dir=$work/project
bundle=$work/release
mkdir -p "$bundle/de25"

# MRA conversion also emits core ROM-header RTL consumed by files.yaml.
JTBIN=$bundle jtframe mra --target de25 --git "${options[@]}" --skipROM --skipPocket "$core"
jtcore "$core" -t de25 "${options[@]}" --nolinter
target=$JTFRAME/target/de25
"$target/copy-project.py" --output "$project_dir" "$core"
qpf=("$project_dir"/*.qpf)
if [[ ${#qpf[@]} != 1 || ! -f ${qpf[0]} ]]; then
    echo "Expected one generated DE25 Quartus project for $core" >&2
    exit 1
fi
project=${qpf[0]##*/}
project=${project%.qpf}

cp -a "$ghrd" "$project_dir/ip/terasic-ghrd"

cd "$project_dir/ip"
qsys-generate --upgrade-ip-cores terasic-ghrd/peripheral_subsys/ip/peripheral_subsys/sysid.ip
qsys-script --quartus-project="../$project" --rev="$project" --script=create_mister_hps.tcl
cd "$project_dir"
quartus_ipgenerate "$project" -c "$project" --parallel=off --run_default_mode_op
quartus_syn "$project" -c "$project" --set=NUM_PARALLEL_PROCESSORS=1 --set=AUTO_PARALLEL_SYNTHESIS=OFF
quartus_fit "$project" -c "$project"
quartus_asm "$project" -c "$project"
quartus_sta "$project" -c "$project"
"$scripts/check-timing-summary.sh" "output_files/$project.sta.summary"
"$scripts/make-hps-first-rbf.sh" "output_files/$project.sof" \
    "$bundle/de25/$project.rbf" "$inputs/u-boot-spl-dtb.hex" "$work/$project-HPS-FIRST"

cd "$JTROOT"
archive=$JTROOT/release/$project-de25-$(git rev-parse --short HEAD).zip
(cd "$work" && zip -qr "$work/bundle.zip" release)
unzip -tq "$work/bundle.zip"
mv -f "$work/bundle.zip" "$archive"
echo "$archive"
