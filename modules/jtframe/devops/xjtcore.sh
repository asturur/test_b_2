#!/bin/bash
# usage:
# xjtcore <corename> [--debug] target-names...
set -e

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
JTUTIL=$(mktemp -d)
export JTUTIL
trap 'rm -rf -- "$JTUTIL"' EXIT
printf "%08x" 0x$BETAKEY | xxd -r -p > "$JTUTIL/beta.bin"
ls -l $JTUTIL/beta.bin


if [ -e $CORES/$CORENAME/cfg/macros.def ]; then
    # Beta key is enabled for cores listed in beta.yaml
    for TARGET in $*; do
        if jtframe cfgstr $CORENAME --target=$TARGET --output bash | grep -q '^export JTFRAME_SKIP='; then
            echo "Skipping $CORENAME for $TARGET because of JTFRAME_SKIP"
            continue
        fi
        mra_args=()
        if [ "$TARGET" = de25 ]; then
            mra_args=(--target "$TARGET")
        fi
        if [ "$TARGET" != pocket ]; then SKIPPOCKET=--skipPocket; else unset SKIPPOCKET; fi
        jtframe mra $NODBG "${mra_args[@]}" --skipROM $SKIPPOCKET "$CORENAME"
        echo "Compiling for $TARGET"
        jtutil seed --max-trials "${JTFRAME_SEED_TRIALS:-8}" "$CORENAME" -"$TARGET" $NODBG --nolinter
        # Seed builds use their own directories. Preserve standalone DE25 sources.
        if [ "$TARGET" != de25 ]; then rm -rf "$CORES/$CORENAME/$TARGET"; fi
    done
fi
