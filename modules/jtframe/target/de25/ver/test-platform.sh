#!/usr/bin/env bash
set -euo pipefail
ver=$(cd "$(dirname "$0")" && pwd)
hdl=$ver/../hdl
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
run() {
    local tb=$1
    shift
    iverilog -g2012 -s "$tb" -o "$tmp/$tb" "$ver/$tb.sv" "$@"
    vvp "$tmp/$tb"
}
run hdmi_modes_tb "$hdl/sys/hps_io.sv" "$hdl/platform/"de25_{mister_gp_bridge,hdmi_switch,direct_video}.sv
run scaler_controls_tb "$hdl/platform/de25_video_window.sv" "$hdl/sys/math.sv"
run audio_modes_tb "$hdl/platform/de25_mister_audio_v2.sv"
run audio_filter_tb "$hdl/platform/de25_audio_control.sv" "$hdl/sys/audio_out.sv" "$hdl/sys/iir_filter.v"
iverilog -g2012 -DDE25_GAME_REF_HZ=49152000 -s si5332_startup_tb -o "$tmp/startup" \
    "$ver/si5332_startup_tb.sv" "$hdl/platform/"de25_{platform_v2_clock_service,si5332_out0,si5332_address_probe,si5332_service,i2c_register_master,clock_frequency_monitor}.sv
for scenario in 0 1 2 3 4 5 6; do
    vvp "$tmp/startup" "+case=$scenario"
done
"$ver/test-video-reset.sh"
(
    cd "$tmp"
    nvc --std=2008 --ieee-warnings=off -a "$hdl/sys/ascal.vhd" "$ver/scaled_video_tb.vhd" \
        -e scaled_video_tb -r
)
