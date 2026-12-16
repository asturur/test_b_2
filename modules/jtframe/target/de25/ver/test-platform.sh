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
    (cd "$tmp" && vvp "./$tb")
}
python3 "$ver/check-pll.py"
# Exercise the full OSD ROM, including addresses above the eight-bit boundary.
python3 -c 'print(" ".join(f"{(i * 13 + i // 256) % 256:02x}" for i in range(1024)))' > "$tmp/cfgstr.hex"
run rom_transfer_tb "$hdl/sys/hps_io.sv" "$hdl/jtframe_de25_dwnld.v" "$hdl/../../../hdl/ram/jtframe_rpwp_ram.v"
run hps_reset_tb "$hdl/sys/de25_hps_warm_reset_handshake.sv"
run hdmi_modes_tb "$hdl/sys/hps_io.sv" "$hdl/sys/"de25_{mister_gp_bridge,hdmi_switch,direct_video}.sv
run scandoubler_tb "$hdl/sys/"{scandoubler,scanlines}.v "$hdl/../../../hdl/ram/jtframe_rpwp_ram.v"
run crt_video_tb "$hdl/sys/"{arcade_video.v,video_mixer.sv,scandoubler.v,gamma_corr.sv,video_freezer.sv} \
    "$hdl/sync_fix.sv" "$hdl/../../../hdl/ram/jtframe_rpwp_ram.v"
run scaler_controls_tb "$hdl/sys/de25_video_window.sv" "$hdl/sys/math.sv" "$hdl/sys/shadowmask.sv"
run adv7513_rate_tb "$hdl/sys/adv7513_init.sv"
run audio_modes_tb "$hdl/sys/de25_mister_audio_v2.sv"
run audio_filter_tb "$hdl/sys/de25_audio_control.sv" "$hdl/sys/audio_out.sv" "$hdl/sys/iir_filter.v"
iverilog -g2012 -DDE25_GAME_REF_HZ=49152000 -s si5332_startup_tb -o "$tmp/startup" \
    "$ver/si5332_startup_tb.sv" "$hdl/sys/"de25_{platform_v2_clock_service,si5332_out0,si5332_address_probe,si5332_service,i2c_register_master,clock_frequency_monitor}.sv
for scenario in 0 1 2 3 4 5 6; do
    vvp "$tmp/startup" "+case=$scenario"
done
"$ver/test-video-reset.sh"
(
    cd "$tmp"
    nvc --std=2008 --ieee-warnings=off -a "$hdl/sys/ascal.vhd" "$ver/scaled_video_tb.vhd" \
        -e scaled_video_tb -r
)
