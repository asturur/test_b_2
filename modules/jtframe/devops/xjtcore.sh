#!/bin/bash
# usage:
# xjtcore <corename> [--debug] target-names...
set -e

compile_de25() (
    set -o pipefail
    trap - EXIT
    if [[ ! $CORENAME =~ ^[a-z0-9_]+$ ]]; then
        echo "Invalid DE25 core name: $CORENAME" >&2
        exit 2
    fi
    : "${DE25_PLATFORM_INPUTS:?Set DE25_PLATFORM_INPUTS to the mounted DE25 board inputs}"
    inputs=$(cd -- "$DE25_PLATFORM_INPUTS" && pwd)
    target=$JTFRAME/target/de25
    scripts=$target/scripts
    ghrd=${DE25_GHRD:-$inputs/terasic-ghrd}

    # Keep the HPS partition and its GHRD component declaration matched.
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

    work=$(mktemp -d)
    if [[ ${DE25_KEEP_WORK:-0} == 1 ]]; then
        echo "DE25 Quartus work directory: $work"
    else
        trap 'rm -rf -- "$work"' EXIT
    fi
    project_dir=$work/project
    bundle=$work/release
    mkdir -p "$bundle/de25"

    # MRA conversion also emits the ROM-header RTL needed by source generation.
    mode=${NODBG:---debug}
    JTBIN=$bundle jtframe mra --target de25 --git "$mode" --skipROM --skipPocket "$CORENAME"
    jtcore "$CORENAME" -t de25 "$mode" --nolinter
    "$target/copy-project.py" --output "$project_dir" "$CORENAME"
    qpf=("$project_dir"/*.qpf)
    if [[ ${#qpf[@]} != 1 || ! -f ${qpf[0]} ]]; then
        echo "Expected one generated DE25 Quartus project for $CORENAME" >&2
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
)

git config --global --add safe.directory /jtcores
cd /jtcores
export JTROOT=$(pwd)
export JTFRAME=$JTROOT/modules/jtframe

source $JTFRAME/bin/setprj.sh > /dev/null
export PATH=$PATH:/usr/local/go/bin

# 1st argument is the core name
CORENAME=$1
shift
# next argument can enable debug mode; release mode (--nodbg) is the default
NODBG=--nodbg
if [ "${1:-}" = --debug ]; then
    NODBG=
    shift
fi

if [ -z "$BETAKEY" ]; then
    BETAKEY=`printf "%04X%04X" $RANDOM $RANDOM`
    echo "WARNING: remote compilation with no beta key. Assigning random one"
fi

# Each invocation must use the same beta key for source generation and MRA
# packaging, even when another core builds in this container concurrently.
export JTUTIL=/jtutil
if [[ " $* " == *" de25 "* ]]; then
    JTUTIL=$(mktemp -d)
    trap 'rm -rf -- "$JTUTIL"' EXIT
else
    mkdir -p "$JTUTIL"
fi
printf "%08x" 0x$BETAKEY | xxd -r -p > "$JTUTIL/beta.bin"
ls -l $JTUTIL/beta.bin


if [ -e $CORES/$CORENAME/cfg/macros.def ]; then
    # Beta key is enabled for cores listed in beta.yaml
    for TARGET in $*; do
        if jtframe cfgstr $CORENAME --target=$TARGET --output bash | grep -q '^export JTFRAME_SKIP='; then
            echo "Skipping $CORENAME for $TARGET because of JTFRAME_SKIP"
            continue
        fi
        if [ "$TARGET" = de25 ]; then
            compile_de25
            continue
        fi
        if [ $TARGET != pocket ]; then SKIPPOCKET=--skipPocket; else unset SKIPPOCKET; fi
        jtframe mra $NODBG --skipROM $SKIPPOCKET $CORENAME
        echo "Compiling for $TARGET"
        jtutil seed --max-trials 8 $CORENAME -$TARGET $NODBG --nolinter
        # recover hard disk space
        rm -rf $CORES/$CORENAME/$TARGET
    done
fi
