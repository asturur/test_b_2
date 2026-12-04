#!/bin/bash
set -euo pipefail

output=${1:?Pass the DE25 build input directory}
scripts=$(cd -- "$(dirname -- "$0")" && pwd)
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT

platform_archive=de25-platform-v2-build-artifacts-20260825.tar.gz
terasic_archive=DE25-Nano_revB_v.1.0.0_ResourcePackage.zip
gh release download de25-platform-v2-20260825 --repo ahmadexp/MiSTer-DE25-Nano \
    --pattern "$platform_archive" --dir "$stage"
curl --fail --location --silent --show-error --retry 3 \
    "https://dl2.terasic.com/resources/de25-nano/$terasic_archive" \
    --output "$stage/$terasic_archive"
(
    cd "$stage"
    sha256sum -c "$scripts/build-inputs.sha256"
)

mkdir -p "$output/terasic-ghrd"
tar -xzf "$stage/$platform_archive" -C "$output" --strip-components=2 \
    artifacts/menu-v2/de25_mister_hps_fdcd_synth.qdb
cp "$scripts/fdcd.hps-io-hash" "$output/menu_v2.rbf.hps-io-hash"

ghrd=Demonstration/SoC_FPGA/GHRD
unzip -p "$stage/$terasic_archive" "$ghrd/software/u-boot/spl/u-boot-spl-dtb.hex" \
    > "$output/u-boot-spl-dtb.hex"
while IFS= read -r file; do
    mkdir -p -- "$output/terasic-ghrd/$(dirname -- "$file")"
    unzip -p "$stage/$terasic_archive" "$ghrd/$file" > "$output/terasic-ghrd/$file"
done < "$scripts/ghrd-files.txt"
