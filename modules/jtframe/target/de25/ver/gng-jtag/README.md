# GNG JTAG validation

The supplied Ghosts 'n Goblins (World set 1) standalone project was built with
Quartus Pro 25.3.1 patch 1.02 and tested on a DE25-Nano Rev. B on 2026-11-27.
The source fixes from that build are integrated into the DE25 target here.
The branch's newer selectable reference-clock startup is preserved. The
recorded FPGA hashes identify the tested standalone build, not a new build
of the complete current checkout.

## What changed

- Give the download engine's Verilog arrays explicit bounds.
- Declare the video mixer's RGB wires outside the generate block that drives
  them, so downstream logic can use the same signals.
- Create the forwarded SDRAM clock before asynchronous clock grouping, and
  keep every game PLL output and that pin clock together. Do not recreate it
  when the SDRAM constraints are sourced again.
- Assert reset immediately on PLL-lock loss and synchronize its release
  through three game-clock stages.
- Move the video measurement state into explicit module scope with distinct
  names for the video, reference, and HDMI clock domains. Quartus previously
  reported the video-domain outputs as undriven and returned 0x0 resolution.
- Offer a guarded, read-only UIO command (`0x7e`) for test input readback.

The logo-over-level observation was an attract screen after the test failed
to credit/start the game. Short coin pulses added credits; longer ones cleared
them. JTAG diagnostic reads during the active button interval extended the
original pulse. `test-reset.tcl` now requests a 50 ms coin pulse, bounds the
entire press/release transaction to less than 200 ms, and reads diagnostics
after release. It does not modify game ROM or clear character RAM.

## Recorded results

- All 81 timing-summary entries passed. Minimum setup slack was +0.484 ns;
  SDRAM output setup was +1.722 ns and input setup was +0.484 ns.
- Live resolution reads and RGB24 framebuffers agreed on 256x224 at about
  59.6374 Hz, before/after ROM loading and after all three resets.
- All three reset cycles showed one credit, then first-level gameplay without
  the title logo. The three paused framebuffers matched within each cycle.
- The complete coin transactions took 103, 87, and 105 ms respectively.
- The final right/fire input moved the player and increased the score.
- All 17 ROM CRCs matched the MRA. The patched 360448-byte ROM transferred in
  499633 ms at 3 MHz, with 3116 ACK checks. No ROM bytes are stored here.
- Final GPO was `00000000`, core identity was `5CA623A4`, buttons were released,
  and the game was resumed. No board login or QSPI write was needed.

The [reset log](results/test-reset.log), [input readback](results/host-state-probe.log),
[coin-duration experiment](results/coin-duration-test.log), and
[timing summary](results/jtgng.sta.summary) retain the measured evidence.
Physical HDMI display, audio, a physical controller, and Linux runtime RBF
loading were not tested. Existing Design Assistant CDC/reset/constraint
findings, sound-table padding, and warm-reset initialization warnings remain.
This is hardware validation of the stated test build, not production signoff.

Tested FPGA-first SOF SHA-256:
`b7324c87477cc44b46f13eaa4ba01eaa4c9c1dc8e80d9c2f40e1e8d38c3fda09`

Packaged runtime RBF SHA-256:
`4429b13eb53a1e7d62ffa0a8fe8cac958cfb39b45a7fb13e5719d91bfa374dc1`

## Source-port checks

On 2026-11-28, `jtcore gng -t de25 --nolinter -d DE25_GNG_DIAGNOSTICS`
and `copy-project.py gng` completed with Go 1.23.4 on Linux. All 263 source
references in the standalone QIP resolved, and all six fixed HDL/constraint
files matched this checkout. The separate video-counter simulation passed
at 256x224 and 320x240; reset assertion/release passed across nine lock phases.
The source-generation check skipped the general core linter and did not
repeat the Quartus build or hardware test of the complete current checkout.

## Repeating the test

From a configured checkout, enable the optional readback command and generate
an ordinary standalone project:

```sh
jtcore gng -t de25 -d DE25_GNG_DIAGNOSTICS
modules/jtframe/target/de25/copy-project.py gng
```

Build with the licensed GHRD/generated IP, matching FDCD synthesis partition,
and bootloader. The normal template uses HPS-first initialization for runtime
packaging. For the complete JTAG SOF used here, assemble the same fitted design
with `HPS_INITIALIZATION "After INIT_DONE"` and embed the matching SPL using
`quartus_pfg -c input.sof jtgng_FPGA_FIRST.sof -o hps_path=u-boot-spl-dtb.hex`.
A runtime phase-2 RBF alone is not a complete cold-boot JTAG image.

Assemble your own MRA and ROM archive:

```sh
python3 assemble_mra.py --mra gng-world1.mra --zip gng.zip --out work
```

Put the SOF, generated `gng.rom`, `gng.mod`, `gng.dip`, and the Tcl scripts in
`/work` in the Quartus container. Select the actual cable shown by
`jtagconfig`; the recorded test used 3 MHz with automatic clock adjustment off.
Program the SOF, then run one System Console session at a time:

```sh
system-console --script=/work/host-state-probe.tcl
system-console --script=/work/load-game.tcl
system-console --script=/work/test-reset.tcl
```

Other software must leave the MiSTer GPO alone during this test. The host-state
probe asserts and releases game reset; run it before loading/testing the game.
If System Console fails to discover the JTAG masters, reconnect its debug
service before retrying. That failure alone does not require reprogramming.
The loader accepts the generated GNG version string and checks that it reads
back consistently in three padded transfers.

Decode saved framebuffers with Python 3 and Pillow:

```sh
python3 decode-frames.py work/reset*.bin work/controls-after*.bin
```

The Tcl test checks resolution, reset assertion/release, button release, and
coin-transaction duration. Inspect the credit images for one credit and the
playing images for clean gameplay. Screenshot interpretation is separate from
the script's register assertions. The `0x7e` diagnostic returns joystick 0 low
bits, joystick 1 low bits, status low bits, and configuration in that order;
it is disabled unless `DE25_GNG_DIAGNOSTICS` is defined.
