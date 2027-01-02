#!/bin/bash
set -euo pipefail

output=${1:?Pass the DE25 build input directory}
quartus_version=${2:-25.3.1}
scripts=$(cd -- "$(dirname -- "$0")" && pwd)
target=$(dirname -- "$scripts")

case "$quartus_version" in
    25.3.1)
        partition=fdcd
        ;;
    26.3)
        partition=ae17
        ;;
    *)
        echo "Unsupported DE25 Quartus version: $quartus_version" >&2
        exit 1
        ;;
esac

verify_input() (
    local directory=$1 file=$2
    cd -- "$directory"
    awk -v file="$file" '$2 == file' "$scripts/build-inputs.sha256" | sha256sum -c -
)

qdb="de25_mister_hps_${partition}_synth.qdb"
verify_input "$target" "$qdb"

stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
terasic_archive=DE25-Nano_revB_v.1.0.0_ResourcePackage.zip
curl --fail --location --silent --show-error --retry 3 \
    "https://dl2.terasic.com/resources/de25-nano/$terasic_archive" \
    --output "$stage/$terasic_archive"
verify_input "$stage" "$terasic_archive"

mkdir -p "$output/terasic-ghrd"
cp -- "$target/$qdb" "$output/"
cp -- "$scripts/$partition.hps-io-hash" "$output/menu_v2.rbf.hps-io-hash"

ghrd=Demonstration/SoC_FPGA/GHRD
unzip -p "$stage/$terasic_archive" "$ghrd/software/u-boot/spl/u-boot-spl-dtb.hex" \
    > "$output/u-boot-spl-dtb.hex"
while IFS= read -r file; do
    mkdir -p -- "$output/terasic-ghrd/$(dirname -- "$file")"
    unzip -p "$stage/$terasic_archive" "$ghrd/$file" > "$output/terasic-ghrd/$file"
done < "$scripts/ghrd-files.txt"
