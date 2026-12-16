#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
ver_dir=$(cd "$(dirname "$0")" && pwd)
target_dir=$(dirname "$ver_dir")
frame_dir=$(cd "$target_dir/../.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

# Compile the actual target logic, without requiring generated Quartus IP.
python3 - "$target_dir" "$test_dir" <<'PY'
from pathlib import Path
import re
import sys

target, output = map(Path, sys.argv[1:])
source = (target / "hdl/sys/hps_io.sv").read_text()
video = re.search(r"^module video_calc\b.*?^endmodule", source, re.M | re.S)
if video is None:
    raise SystemExit("video_calc module not found")
(output / "video_calc.sv").write_text(video.group() + "\n")
source = (target / "hdl/jtframe_emu.sv").read_text()
start = source.index("wire pll_locked_raw;")
end = source.index("wire sys_rst;", start)
(output / "pll-lock-reset.vh").write_text(source[start:end])
PY

iverilog -g2012 -s video_calc_tb -o "$test_dir/video.vvp" \
    "$test_dir/video_calc.sv" "$ver_dir/video_calc_tb.sv"
vvp "$test_dir/video.vvp"
iverilog -g2012 -s reset_release_test -I "$test_dir" \
    -o "$test_dir/reset.vvp" "$ver_dir/reset_release_tb.v" \
    "$frame_dir/hdl/jtframe_reset.v"
vvp "$test_dir/reset.vvp"
