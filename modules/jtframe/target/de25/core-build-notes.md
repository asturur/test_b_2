# DE25 core build notes for Jotego

These notes record the changes that came out of testing JTCORES on the DE25-Nano Rev. B, along with the remaining build failures. The current builds use Quartus Pro 25.3.1 with patch 1.02 and the shared `xjtcore.sh` and `jtutil seed` flow. Each core entry records the outcome at the point where it was last tested. When a compiled core misses timing, the queue records the failed checks and continues to the next core.

## Shared changes

- The DE25 project owns its HPS preparation hook. Quartus uses the same pre-flow mechanism as MiSTer. DE25's hook prepares the Agilex 5 HPS and LPDDR4 files from the Terasic reference design. The shared runner calls the normal Quartus compile command for both targets. Commits `a857e46` and `81c545d`. [DE25 project settings](de25.qsf)
- DE25 defines `FAMILY_AGILEX5=1`. The JTFRAME RAM with a dedicated read port and write port uses an M20K block when this macro is defined. The default M9K hint remains available for the other targets. Commit `760b5e4`. [Target macros](target.def) · [RAM declaration](../../hdl/ram/jtframe_rpwp_ram.v#L24)
- Packaging checks that each core RBF expects the same ARM I/O and LPDDR4 settings already configured by the DE25 Menu boot image. Quartus records those settings as an HPS I/O compatibility fingerprint. The build compares the RBF's fingerprint with the expected value in `menu_v2.rbf.hps-io-hash`. [Packaging check](scripts/make-hps-first-rbf.sh#L39)

## 1942

Passed the shared Quartus flow with **+0.447 ns setup slack** and **+0.000 ns hold slack**. The seed runner released the RBF. This run served as the check that the shared compiler flow worked for DE25. No edits to the 1942 game HDL were needed for that build.

## 1943

The first build stopped because Quartus rejected the JTFRAME read/write RAM's M9K hint on Agilex 5. The shared `FAMILY_AGILEX5` change selects M20K and cleared that error. Quartus then compiled the core and passed all 87 timing checks.

Packaging initially looked for the expected ARM I/O and LPDDR4 fingerprint under the old `recovery-078a` directory. Setting `DE25_EXPECTED_HPS_IO_HASH_FILE` to the mounted `menu_v2.rbf.hps-io-hash` supplied the fingerprint from the current Menu boot image. The retry used the existing SOF and produced a verified ZIP with the RBF and eight MRAs. This was a build environment change.

## '88 Games

Passed the shared build with **+0.475 ns setup slack** and **+0.000 ns hold slack**. The ZIP contains the RBF and three MRAs. The build used the same packaging environment as 1943 and needed no syntax fixes.

## Ajax

The first build stopped in synthesis with Quartus error 22556 at the shared 8 KiB communication RAM. Both CPUs can read and write it. The sub CPU port runs at 24 MHz and the main CPU port runs at 48 MHz. That is a true dual-port RAM with two clocks. [RAM instance](../../../../cores/ajax/hdl/jtajax_sub.v#L85) · [Clock wiring](../../../../cores/ajax/hdl/jtajax_game.v#L82)

Quartus suggests its dual-clock RAM emulator. Altera specifies a minimum fast-to-slow clock ratio of 7:1 and different read latency on each port. Ajax uses 2:1 and its RAM has a synchronous read on each enabled port edge. [Altera dual-clock RAM guide](https://docs.altera.com/r/docs/813901/25.1.1/embedded-memory-user-guide-agilextm-5-fpgas-and-socs/true-dual-port-dual-clock-emulator) · [JTFRAME RAM behavior](../../hdl/ram/jtframe_dual_ram.v#L203)

The local fix adds a `CLK0_HALF_RATE` option to the shared JTFRAME RAM. It requires the rising edges of clock 0 to coincide with every second rising edge of clock 1. Ajax selects that option. Its DE25 PLL generates both outputs with zero phase shift. The Agilex 5 implementation clocks both RAM ports at 48 MHz and enables the sub CPU's port only on its original 24 MHz edges.

A focused simulation matched the original RTL's access edges and readback in both directions. Quartus inferred the communication RAM, and the DE25 build passed with **+0.478 ns setup slack** and **+0.000 ns hold slack**. This change affects memory timing and needs a separate review from syntax fixes. [Shared JTFRAME RAM](../../hdl/ram/jtframe_dual_ram.v) · [DE25 game clocks](hdl/jtframe_emu.sv#L264) · [Altera single-clock RAM mode](https://docs.altera.com/r/docs/813901/25.1.1/embedded-memory-user-guide-agilextm-5-fpgas-and-socs/single-clock-mode)

## Aliens

Passed the shared DE25 build with **+0.448 ns setup slack** and **+0.000 ns hold slack**. It built with the shared Ajax RAM change present and needed no Aliens-specific edits. The verified ZIP contains the RBF and 21 MRAs.

## Arbalester

Passed the shared DE25 build with **+0.462 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and the Arbalester and Meta Fox MRAs.

## Bionic Commando

Passed the shared DE25 build with **+0.478 ns setup slack** and **+0.000 ns hold slack**. The `biocom` core needed no code edits. The verified ZIP contains the RBF and seven MRAs for Bionic Commando and Top Secret.

## Black Tiger

Passed the shared DE25 build with **+0.478 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and three MRAs.

## Block Out

Passed the shared DE25 build with **+0.416 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and four MRAs.

## Bubble Bobble

Passed the shared DE25 build with **+0.415 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and 12 MRAs.

## Caliber 50

Passed the shared DE25 build with **+0.431 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and one MRA.

## Circus Charlie

Passed the shared DE25 build with **+0.183 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and six MRAs.

## Combat School

Passed the shared DE25 build with **+0.457 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and three MRAs.

## Commando

Passed the shared DE25 build with **+0.406 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and seven MRAs.

## Contra

Passed the shared DE25 build with **+0.471 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and seven MRAs.

## CPS1

Quartus compiled the core, but it missed setup timing on two clock groups. The worst path ran from the SDRAM input `DRAM_DQ[1]` to the controller's `dout[1]` register on the 96 MHz game clock. It missed setup by **9.468 ns**. The native HDMI clock group also missed setup by **0.542 ns**. The timing reports were saved and the queue continued to CPS1.5. No CPS1 edits were made.

A follow-up TimeQuest run on that same fit found **+0.948 ns setup** and **+1.093 ns hold** on the SDRAM reads across all 16 bits and four timing corners once it paired each returned word with the controller edge that uses it. The DE25 SDC now selects that edge for `jtframe_sdram64` in doubled-rate, 180-degree mode. The hold check still accounts for the next burst word arriving one clock later. A focused SDRAM controller simulation with modeled read delays verified the existing burst alignment and latency. Logs are in `release/de25-cps1-read-edge-analysis`. This check used the saved fit. Native HDMI still needs a fix before the full build can pass timing.

A fresh CPS1 build passed with **+0.321 ns worst setup slack** after registering RGB and sync after the shared DE25 HDMI switch. Quartus packed 27 output registers into the I/O cells. Native HDMI setup improved from **−0.542 ns** to **+0.321 ns** and hold was **+3.904 ns**. Scaled HDMI also passed and the worst SDRAM read setup slack was **+0.771 ns**. The mode simulation passed with the additional output stage. Quartus ignored a declaration initializer in the build source. The initializer was removed from the working source and the mode simulation was repeated. The verified ZIP `release/jtcps1-de25-760b5e4.zip` contains the RBF and 159 MRAs. Build reports are in `release/de25-cps1-760b5e4-hdmi-register`. Board testing remains open.

## CPS1.5

Quartus compiled the core and missed setup by **9.368 ns** on the same 96 MHz SDRAM read path as CPS1. The native HDMI clock group also missed setup by **0.632 ns**. The timing reports were saved and the queue continued to CPS2.

## CPS2

Quartus compiled the core and missed setup by **9.368 ns** on the same 96 MHz SDRAM read path as CPS1 and CPS1.5. The native HDMI clock group also missed setup by **0.658 ns**. The timing reports were saved and the queue continued to CPS3.

## CPS3

Quartus reported that `OVF` must be a variable and that several watchdog signals were undeclared. The local fix declares `OVF` as a variable because an `always` block assigns it. It also corrects two `synopsys translate_onn` typos to `translate_on`, so Quartus sees the declarations after the simulation-only sections. The earlier M9K error is covered by the shared Agilex 5 RAM fix. The queue retried CPS3 with both fixes. [SH7604 watchdog](../../hdl/cpu/sh7604/WDT.sv)

With the fixes, Quartus compiled the core. TimeQuest reported **−10.081 ns** of setup slack on the SDRAM read path and **−1.449 ns** on native HDMI. The video timing signal `u_video|u_timing|VS` also appears as an unconstrained clock for setup and hold. The timing reports were saved and the queue continued to Double Dragon.

## Double Dragon

Passed the shared DE25 build with **+0.454 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and seven MRAs.

## Double Dragon II

Passed the shared DE25 build with **+0.508 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and four MRAs.

## Double Dribble

Passed the shared DE25 build with **+0.120 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and two MRAs.

## Exed Exes

Passed the shared DE25 build with **+0.473 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and two MRAs.

## FairyLand Story

Passed the shared DE25 build with **+0.178 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and nine MRAs.

## Fast Lane

Passed the shared DE25 build with **+0.470 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and one MRA.

## GAE1

Passed the shared DE25 build with **+0.399 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and seven MRAs for Big Karnak, Biomechanical Toy, Squash, and Thunder Hoop.

## Gals Panic

Passed the shared DE25 build with **+0.459 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and four MRAs.

## Ghosts 'n Goblins

GNG exposed DE25 platform issues in the video resolution query, PLL reset release, and ROM transfer paths. The video counter state was made explicit so the query returns 256×224. The platform now synchronizes reset release after PLL lock and uses the provided byte length for DDR-backed ROM downloads. The later build passed timing and packaging. An earlier JTAG test confirmed the reported resolution and repeated reset and start cycles. [GNG hardware test](ver/gng-jtag/README.md) · [Platform background](README.md)

The latest queue build passed with **+0.436 ns setup slack** and **+0.000 ns hold slack**. The verified ZIP contains the RBF and 12 MRAs.

## Gradius III

Passed the shared DE25 build with **+0.471 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and five MRAs.

## Gun.Smoke

Passed the shared DE25 build with **+0.454 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and six MRAs.

## Haunted Castle

Passed the shared DE25 build with **+0.494 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and five MRAs.

## Karnov

Passed the shared DE25 build with **+0.428 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and seven MRAs.

## Karate Champ

Passed the shared DE25 build with **+0.479 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and ten MRAs.

## Kicker

Passed the shared DE25 build with **+0.167 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and two MRAs.

## Kiwi

Passed the shared DE25 build with **+0.422 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The build container was missing JTFRAME's `asl` and `p2bin` tools, so the first MRA run omitted custom firmware from four Arkanoid 2 variants. After restoring the tools from the local JTFRAME image, the MRA retry included the firmware in all four variants. The verified ZIP contains the original RBF and 30 MRAs.

## Labyrinth Runner

Passed the shared DE25 build with **+0.469 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and four MRAs.

## Mega Zone

Passed the shared DE25 build with **+0.190 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and six MRAs.

## Meikyu Jima

Passed the shared DE25 build with **+0.419 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and one MRA.

## Midnight Resistance

Passed the shared DE25 build with **+0.422 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF, four MRAs, and the PicoBlaze payload those MRAs load. JTFRAME generated the payload using `opbasm` restored from the local JTFRAME image.

## Mikie

Passed the shared DE25 build with **+0.160 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and four MRAs.

## Moo Mesa

The core configuration defines `JTFRAME_SKIP` for all targets. `xjtcore.sh` exited successfully without running Quartus or producing a ZIP. The queue continued to `mx5k`. [Core macros](../../../../cores/moo/cfg/macros.def#L2)

## MX5000

Passed the shared DE25 build with **+0.400 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and three MRAs.

## NARC

Quartus Pro stopped parsing the TMS34010 dependency with error 17440. These modules use `default_nettype none` and declared their input data types without spelling out the net kind. The local dependency patch adds `wire` to 315 input declarations in the 25 RTL files selected for NARC. Verilator lint and the status-register and register-file tests passed. [First affected declaration](../../../tms34010/rtl/core/tms34010_status_reg.sv#L31)

After the patch, Quartus compiled the core. TimeQuest reported **−9.690 ns** of setup slack from SDRAM input `DRAM_DQ[1]` to `u_io|dout[1]`, and **−0.423 ns** from `hdmi_switch|ack_meta[1]` to `HDMI_TX_D[12]` on native HDMI. The timing reports were saved and the queue continued to Nemesis.

## Nemesis

Quartus Pro reported error 17440 under `default_nettype none` in the core modules and the shared game port include. The patch declares the input and output nets explicitly in the affected Nemesis modules, the common port include, and the template that generates the memory ports. JTFRAME's `go test ./mem` passed with the updated port declarations. [Common game ports](../../hdl/inc/jtframe_common_ports.inc) · [Generated memory ports](../../hdl/inc/ports.v)

After the patch, the build passed with **+0.168 ns setup slack** and **+0.000 ns hold slack**. The verified ZIP contains the RBF and two MRAs. The queue moved the logs, timing reports, and build database to the Mac before starting `ngp`.

## Ninja Gaiden

Passed the shared DE25 build with **+0.493 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and five MRAs. The queue moved the logs, timing report, and build database to the Mac before starting `outrun`.

## Neo Geo Pocket

Passed the shared DE25 build with **+0.444 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and one MRA. The queue moved its logs, timing report, and build database to the Mac before starting Neo Geo Pocket Color.

## Neo Geo Pocket Color

Passed the shared DE25 build with **+0.436 ns setup slack** and **+0.000 ns hold slack**. JTFRAME generated one MRA. The MRA generator noted that `parse.main` does not select a highlighted MRA. The build needed no HDL fixes, and the verified ZIP contains the RBF and the generated MRA. The queue moved the logs, timing report, and build database to the Mac before starting `ninja`.

## Pac-Land

An earlier fit placed the platform PLL in the HPS LPDDR tile. The resulting core expected different ARM I/O and LPDDR4 settings from the Menu boot image, so packaging rejected it. The board pin script now fixes the platform PLL at the validated site. The subsequent Pac-Land build passed with **+0.202 ns setup slack** and **+0.000 ns hold slack**. Its verified ZIP contains the RBF and six MRAs. [Platform PLL placement](hdl/sys/sys.tcl)

## Out Run

Quartus compiled the core. TimeQuest reported **−0.008 ns** of setup slack from SDRAM input `DRAM_DQ[1]` to `dout[1]` on the game clock. The timing report was saved and the queue continued to Pac-Land.

## Renegade / Kunio-kun

Passed the shared DE25 build with **+0.460 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and four MRAs.

## Rastan

Quartus compiled the core. TimeQuest reported **−1.246 ns** of setup slack on the SDRAM read path. The timing report was saved and the queue continued to `riders`.

## RoboCop

The first build stopped at Quartus error 22556 in the 2 KiB RAM shared by the main CPU and the HuC6280. Both sides read and write on separate clocks. The local fix moves the HuC6280's 24 MHz port to port 0 and the main CPU's 48 MHz port to port 1. Each CPU's address, write data, write enable, and read result move with its clock. The RAM uses the same `CLK0_HALF_RATE` option as Ajax. [Shared RAM instance](../../../../cores/cop/hdl/jtcop_prot.v#L198) · [Clock wiring](../../../../cores/cop/hdl/jtcop_game.v#L409)

Simulation matched the original port access edges and readback in both directions. Quartus then inferred the shared RAM, and the build passed with **+0.417 ns setup slack** and **+0.000 ns hold slack**. The verified ZIP contains the RBF and ten MRAs.

## Space Harrier

Quartus compiled the core, but the SDRAM read path from `DRAM_DQ[1]` to the controller's `dout[1]` register missed setup by **0.123 ns**. The timing reports were saved and the queue continued to Karnov.

## System 18

The local syntax fix spells out the 16-element `tilebanks` array as `[0:15]` in a Verilog source file. The number of entries and their indexes are the same. A full DE25 build with this change is pending. [Tile bank declaration](../../../../cores/s18/hdl/jts18_video.v#L113)

## The Final Round

Passed the shared DE25 build with **+0.187 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and two MRAs.

## Twin Cobra

Quartus compiled the core. TimeQuest reported **−5.889 ns** of setup slack on the SDRAM read path from `DRAM_DQ[6]` to `dout[6]` on the 56 MHz game clock. It counted 16 failing endpoints in that clock group. The timing reports were saved and the queue continued to Renegade.

## Wardner

An earlier build selected the expected 56 MHz SDRAM clock and stopped at the shared M9K hint. Commit `760b5e4` addresses that particular error. Wardner still needs a full build with the change.

## ngp

Passed the shared DE25 build with **+0.444 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The verified ZIP contains the RBF and 1 MRAs.

## ngpc

Passed the shared DE25 build with **+0.436 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The verified ZIP contains the RBF and 1 MRAs.

## ninja

Passed the shared DE25 build with **+0.493 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The verified ZIP contains the RBF and 5 MRAs.

## paclan

Passed the shared DE25 build with **+0.202 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The verified ZIP contains the RBF and 6 MRAs.

## pang

Passed the shared DE25 build with **+0.488 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The verified ZIP contains the RBF and 13 MRAs. The queue moved the logs, timing report, and build database to the Mac before starting Parodius.

## paroda

Passed the shared DE25 build with **+0.425 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The verified ZIP contains the RBF and seven MRAs. The queue moved the logs, timing report, and build database to the Mac before starting `pinpon`.

## pinpon

Passed the shared DE25 build with **+0.146 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The verified ZIP contains the RBF and one MRA. The queue moved the logs, timing report, and build database to the Mac before starting `pktgal`.

## Puckman / Galaga hardware

Passed the shared DE25 build with **+0.437 ns setup slack** and **+0.000 ns hold slack**. The build needed no core-specific edits. The verified ZIP contains the RBF and seven MRAs.

## pktgal

Passed the shared DE25 build with **+0.437 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The verified ZIP contains the RBF and 7 MRAs.

## prmr

The build first stopped because `modules/jt539` was unavailable; after initializing the pinned submodule at `a8cc904a9bbee6782e7470c9593d9febccee1a66`, Quartus found a syntax error in `jtprmr_video.v`: the multi-statement `sort_glfgreat` function lacked `begin`/`end`. Adding those delimiters fixed parsing without changing the function logic. The build passed with **+0.467 ns setup slack** and **+0.000 ns hold slack**. The verified ZIP contains the RBF and 2 MRAs. The game's displayed name has not been identified.

## riders

Quartus initially stopped in parsing. In `jtriders_main.v`, the constant net initializer on `adc` was replaced with a separate continuous assignment. In `jtriders_video.v`, a `begin` and `end` were added around the existing multi-statement function body. Both changes preserve the original logic. Quartus then passed with **+0.484 ns setup slack** and **+0.000 ns hold slack**. The verified ZIP contains the RBF and 26 MRAs. [Main module](../../../../cores/riders/hdl/jtriders_main.v) · [Video function](../../../../cores/riders/hdl/jtriders_video.v)

## rastan

The retry with `jt539` completed Quartus full compilation, fit, timing analysis, and assembly, but the JTFRAME timing gate rejected the build. Its two setup failures were recorded and the reports archived. No release RBF/MRA ZIP was produced.

- **-1.246 ns** on `Setup 'core|game_clocks_outclk0'`.

## roadf

Passed the shared DE25 build with **+0.134 ns setup slack** and **+0.000 ns hold slack**. Its 6809 CPU RAM shares the faster DMA clock on DE25; a clock enable selects the aligned CPU edges so Quartus can infer the RAM as a single-clock M20K. The `CLK0_HALF_RATE` setting is passed through `jtframe_sys6809_dma` and only affects the DE25 family path. The verified ZIP contains the RBF and 5 MRAs. Retry logs and the two failed experiments are kept under `release/de25-roadf-760b5e4-*`.

## roc

Passed the shared DE25 build with **+0.148 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The verified ZIP contains the RBF and 2 MRAs.

## roller

Passed the shared DE25 build with **+0.422 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The verified ZIP contains the RBF and 3 MRAs.

## rumble

Passed the shared DE25 build with **+0.420 ns setup slack** and **+0.000 ns hold slack**. The core needed no code edits. The verified ZIP contains the RBF and 4 MRAs.

## rungun

Quartus compiled the core and reported the following timing failures. The timing reports were saved and the queue continued.

- **-9.845 ns** on `Setup 'core|game_clocks_outclk3'`.
- **-0.624 ns** on `Setup 'DE25_HDMI_NATIVE'`.

This retry used the pinned `jt539` submodule at `a8cc904a9bbee6782e7470c9593d9febccee1a66`. Reports are in `release/de25-rungun-760b5e4-jt539`.

## s16

Quartus compiled the core and reported the following timing failures. The timing reports were saved and the queue continued.

- **-0.155 ns** on `Setup 'core|game_clocks_outclk0'`.

## s16b

Quartus compiled the core and reported the following timing failures. The timing reports were saved and the queue continued.

- **-0.085 ns** on `Setup 'core|game_clocks_outclk0'`.

## s18

Passed the DE25 build with **+0.458 ns setup slack** and **+0.000 ns hold slack**. The build used the syntax-only array-bound fix in `cores/s18/hdl/jts18_video.v`. The verified ZIP contains the RBF and 30 MRAs.

## sarms

Passed the DE25 build with **+0.388 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 4 MRAs.

## sbaskt

Passed the DE25 build with **+0.166 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 4 MRAs.

## sectnz

Passed the DE25 build with **+0.438 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 7 MRAs.

## sf

Passed the DE25 build with **+0.407 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 4 MRAs.

## shanon

Quartus compiled the core and reported the following timing failures. The timing reports were saved and the queue continued.

- **-0.039 ns** on `Setup 'core|game_clocks_outclk0'`.

## shouse

Passed the DE25 build with **+0.161 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 39 MRAs.

## simson

Passed the DE25 build with **+0.434 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 22 MRAs.

## skykid

Passed the DE25 build with **+0.184 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 5 MRAs.

## slap

Passed the DE25 build with **+0.437 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 5 MRAs.

## slyspy

Passed the DE25 build with **+0.458 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 5 MRAs.

## taitox

Passed the DE25 build with **+0.397 ns setup slack** and **+0.000 ns hold slack** after a syntax-only fix in `cores/taitox/hdl/jttaitox_game.v`: the initialized `ram_ok` net declaration was rewritten as a separate continuous assignment. The verified ZIP contains the RBF and 5 MRAs.

## thundr

Passed the DE25 build with **+0.178 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 5 MRAs.

## tmnt

Passed the DE25 build with **+0.372 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 15 MRAs.

## toki

Passed the DE25 build with **+0.490 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 7 MRAs.

## tora

Passed the DE25 build with **+0.450 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 11 MRAs.

## track

Passed the DE25 build on seed 0 with **+0.137 ns setup slack**, **+0.000 ns hold slack**, and **+7.279 ns recovery slack**. The first attempt failed with Quartus Error 22556 because Agilex 5 cannot infer Track’s 2 KiB NVRAM as dual-clock true dual-port RAM. The core opts into the existing `.CLK0_HALF_RATE(1)` RAM mode on `u_cpu` in `cores/track/hdl/jttrack_main.v`; this clocks both RAM ports from the faster clock and enables the CPU port on every other edge. A focused RTL comparison reported identical outputs over 6,145 fast-clock edges. Hardware behavior is not yet verified. The verified ZIP `release/jttrack-de25-760b5e4-half-rate.zip` contains the RBF and 4 MRAs. The successful run trace is merged into the cumulative Quartus file-open inventory.

## trojan

Passed the DE25 build with **+0.484 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 5 MRAs.

## twin16

Passed the DE25 build with **+0.167 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP contains the RBF and 7 MRAs.

## vigil

Passed the DE25 build on seed 0 with **+0.204 ns setup slack** and **+0.000 ns hold slack**. No source fixes were needed. The verified ZIP `release/jtvigil-de25-760b5e4.zip` contains the RBF and 7 MRAs; the Quartus file-open trace is merged into the cumulative inventory.

## vlfied

Quartus completed full compilation, but the timing gate failed on seed 0: **-1.267 ns setup slack**, **+0.000 ns hold slack**, and **+6.968 ns recovery slack**. The timing reports and build database are archived under `release/de25-vlfied-760b5e4-timing`; no release ZIP was produced. Its file-open trace is merged into the cumulative inventory. The queue continued because this is a timing failure.

## wardnr

Quartus completed full compilation, but the timing gate failed on seed 0: **-5.879 ns setup slack**, **+0.000 ns hold slack**, and **+7.050 ns recovery slack**. The timing reports and build database are archived under `release/de25-wardnr-760b5e4-timing`; no release ZIP was produced. Its file-open trace is merged into the cumulative inventory. The queue continued because this is a timing failure.

## wc

Passed the DE25 build on seed 0 with **+0.180 ns setup slack**, **+0.000 ns hold slack**, and **+7.198 ns recovery slack**. No source fixes were needed. The verified ZIP `release/jtwc-de25-760b5e4.zip` contains the RBF and 6 MRAs; the Quartus file-open trace is merged into the cumulative inventory.

## wwfss

Passed the DE25 build on seed 0 with **+0.496 ns setup slack**, **+0.000 ns hold slack**, and **+6.696 ns recovery slack**. No source fixes were needed. The verified ZIP `release/jtwwfss-de25-760b5e4.zip` contains the RBF and 6 MRAs; the Quartus file-open trace is merged into the cumulative inventory.

## xmen

Passed the DE25 build on seed 0 with **+0.488 ns setup slack**, **+0.000 ns hold slack**, and **+6.745 ns recovery slack**. No source fixes were needed. The verified ZIP `release/jtxmen-de25-760b5e4.zip` contains the RBF and 11 MRAs; the Quartus file-open trace is merged into the cumulative inventory.

## yiear

Passed the DE25 build on seed 0 with **+0.174 ns setup slack**, **+0.000 ns hold slack**, and **+6.890 ns recovery slack**. No source fixes were needed. The verified ZIP `release/jtyiear-de25-760b5e4.zip` contains the RBF and 2 MRAs; the Quartus file-open trace is merged into the cumulative inventory.

## Timing fix rebuilds

Rebuilt the recorded timing failures with the registered DE25 HDMI output and corrected SDRAM read constraint.

### cps1_timing_fix

Passed with **+0.321 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jtcps1-de25-760b5e4_timing_fix.zip` contains the RBF and 159 MRAs. The Quartus file trace and timing reports are in `release/de25-cps1-760b5e4_timing_fix`.

### cps15_timing_fix

Passed with **+0.250 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jtcps15-de25-760b5e4_timing_fix.zip` contains the RBF and 19 MRAs. The Quartus file trace and timing reports are in `release/de25-cps15-760b5e4_timing_fix`.

### cps2_timing_fix

Passed with **+0.266 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jtcps2-de25-760b5e4_timing_fix.zip` contains the RBF and 320 MRAs. The Quartus file trace and timing reports are in `release/de25-cps2-760b5e4_timing_fix`.

### cps3_timing_fix

Completed Quartus compilation and still failed timing. **-10.213 ns** on `Setup 'core|game_clocks_outclk3'`, **-0.451 ns** on `Setup 'DE25_HDMI_NATIVE'`; unconstrained setup, hold paths. No release ZIP. The Quartus file trace and timing reports are in `release/de25-cps3-760b5e4_timing_fix`.

### harier_timing_fix

Completed Quartus compilation and still failed timing. **-0.020 ns** on `Setup 'core|game_clocks_outclk0'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-harier-760b5e4_timing_fix`.

### ktiger_timing_fix

Completed Quartus compilation and still failed timing. **-5.929 ns** on `Setup 'core|game_clocks_outclk0'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-ktiger-760b5e4_timing_fix`.

### narc_timing_fix

Completed Quartus compilation and still failed timing. **-9.725 ns** on `Setup 'core|game_clocks_outclk3'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-narc-760b5e4_timing_fix`.

### outrun_timing_fix

Completed Quartus compilation and still failed timing. **-0.121 ns** on `Setup 'core|game_clocks_outclk0'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-outrun-760b5e4_timing_fix`.

### rastan_timing_fix

Completed Quartus compilation and still failed timing. **-1.135 ns** on `Setup 'core|game_clocks_outclk0'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-rastan-760b5e4_timing_fix`.

### rungun_timing_fix

Completed Quartus compilation and still failed timing. **-9.818 ns** on `Setup 'core|game_clocks_outclk3'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-rungun-760b5e4_timing_fix`.

### s16_timing_fix

Completed Quartus compilation and still failed timing. **-0.043 ns** on `Setup 'core|game_clocks_outclk0'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-s16-760b5e4_timing_fix`.

### s16b_timing_fix

Passed with **+0.011 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jts16b-de25-760b5e4_timing_fix.zip` contains the RBF and 80 MRAs. The Quartus file trace and timing reports are in `release/de25-s16b-760b5e4_timing_fix`.

### shanon_timing_fix

Completed Quartus compilation and still failed timing. **-0.073 ns** on `Setup 'core|game_clocks_outclk0'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-shanon-760b5e4_timing_fix`.

### vlfied_timing_fix

Completed Quartus compilation and still failed timing. **-1.134 ns** on `Setup 'core|game_clocks_outclk0'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-vlfied-760b5e4_timing_fix`.

### wardnr_timing_fix

Completed Quartus compilation and still failed timing. **-5.912 ns** on `Setup 'core|game_clocks_outclk0'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-wardnr-760b5e4_timing_fix`.

## 56 MHz SDRAM phase

Twin Cobra and Wardner both use the inverted 56 MHz SDRAM output of `pll7000`. On Twin Cobra's saved fit, the controller's later read edge met setup, and the next burst word could arrive too soon for hold. Moving the SDRAM clock about 3 ns later restored read hold while keeping write setup and hold positive. Quartus generated the forwarded phase at 11.905 ns (240 degrees), and the existing controller passed simulation at both modeled read-delay extremes. The DE25 constraint now checks the later edge for `jtframe_sdram64` in this mode and checks hold against the following burst word.

### ktiger_56mhz_timing_fix

Rebuilt at 56 MHz with the DE25 forwarded clock shifted to 240 degrees and the next read edge constrained. Passed with **+1.106 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jtktiger-de25-760b5e4_56mhz_timing_fix.zip` contains the RBF and 9 MRAs. The Quartus file trace and timing reports are in `release/de25-ktiger-760b5e4_56mhz_timing_fix`.

SDRAM read setup and hold were **+8.024 ns** and **+0.741 ns**. SDRAM write setup and hold were **+7.485 ns** and **+2.178 ns**.

### wardnr_56mhz_timing_fix

Rebuilt at 56 MHz with the DE25 forwarded clock shifted to 240 degrees and the next read edge constrained. Passed with **+0.999 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jtwardnr-de25-760b5e4_56mhz_timing_fix.zip` contains the RBF and 3 MRAs. The Quartus file trace and timing reports are in `release/de25-wardnr-760b5e4_56mhz_timing_fix`.

SDRAM read setup and hold were **+8.229 ns** and **+0.685 ns**. SDRAM write setup and hold were **+7.705 ns** and **+2.208 ns**.

## 50.35 MHz SDRAM phase

Advancing the base-rate `pll6293` SDRAM output from 5.497 ns to 5.276 ns gives the controller more read setup time and spends some of the write setup margin. All five cores passed a fresh fit. Space Harrier and Shanon use nearly all their modeled setup budget.

### outrun_50mhz_timing_fix

Rebuilt at 50.35 MHz with the DE25 forwarded SDRAM clock advanced from 5.497 ns to 5.276 ns. Passed with **+0.037 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jtoutrun-de25-760b5e4_50mhz_timing_fix.zip` contains the RBF and 16 MRAs. The Quartus file trace and timing reports are in `release/de25-outrun-760b5e4_50mhz_timing_fix`.

### s16b_50mhz_timing_fix

Rebuilt at 50.35 MHz with the DE25 forwarded SDRAM clock advanced from 5.497 ns to 5.276 ns. Passed with **+0.008 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jts16b-de25-760b5e4_50mhz_timing_fix.zip` contains the RBF and 80 MRAs. The Quartus file trace and timing reports are in `release/de25-s16b-760b5e4_50mhz_timing_fix`.

### harier_50mhz_timing_fix

Rebuilt at 50.35 MHz with the DE25 forwarded SDRAM clock advanced from 5.497 ns to 5.276 ns. Passed with **+0.000 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jtharier-de25-760b5e4_50mhz_timing_fix.zip` contains the RBF and 9 MRAs. The Quartus file trace and timing reports are in `release/de25-harier-760b5e4_50mhz_timing_fix`.

### s16_50mhz_timing_fix

Rebuilt at 50.35 MHz with the DE25 forwarded SDRAM clock advanced from 5.497 ns to 5.276 ns. Passed with **+0.019 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jts16-de25-760b5e4_50mhz_timing_fix.zip` contains the RBF and 34 MRAs. The Quartus file trace and timing reports are in `release/de25-s16-760b5e4_50mhz_timing_fix`.

### shanon_50mhz_timing_fix

Rebuilt at 50.35 MHz with the DE25 forwarded SDRAM clock advanced from 5.497 ns to 5.276 ns. Passed with **+0.001 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jtshanon-de25-760b5e4_50mhz_timing_fix.zip` contains the RBF and 6 MRAs. The Quartus file trace and timing reports are in `release/de25-shanon-760b5e4_50mhz_timing_fix`.

## Open 53.37 MHz SDRAM timing

Rastan and Volfied used a 5.499 ns `pll6671` SDRAM phase for the baseline fits. They missed read setup by **1.135 ns** and **1.134 ns**, respectively. The 13.901 ns phase experiment passed timing by selecting JTFRAME's later read mode. That added a read cycle and reduced controller benchmark throughput from **88 MB/s to 79 MB/s** at the fast modeled return delay. The experiment was reverted pending expert review. Its logs and results are archived under `release/de25_phase53` and the per-core `_53mhz_timing_fix` report directories.

A TimeQuest sweep reused each saved fit and shifted the external launch and capture edges together to model changes to PLL output 1. The selected **5.143 ns** phase is seven PLL steps earlier. With the saved routing, Rastan's worst setup slack improves to **−0.778 ns** and its setup TNS improves from **−16.554 ns** to **−10.842 ns**. Volfied improves to **−0.777 ns** worst setup slack and from **−14.302 ns** to **−8.590 ns** setup TNS. Write setup stays positive at **+0.236 ns** and **+0.028 ns**. The **4.735 ns** phase further improves read setup but introduces write setup failures for both cores. Quartus generated the 5.143 ns phase at the original 53.368 MHz clock rate and controller read latency. The per-corner estimates are under `release/de25_phase53_earlier`.

## 96 MHz SDRAM read edge

Run and Gun uses `jtframe_sdram64`, and NARC uses the burst controller. In normal-phase 96 MHz mode, both controllers sample the returned data on the later edge. The DE25 constraint now times that edge for both sets of input registers and protects hold against the next burst word. The focused simulations checked read data at both modeled return-delay extremes. NARC's broader model run stopped on a bank-0 `tRAS` check. Its focused run preloaded SDRAM and checked full-page and short reads.

### rungun_96mhz_timing_fix

Rebuilt at 96 MHz with the SDRAM input setup checked on the controller’s later read edge and hold checked against the next burst word. Passed with **+0.252 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jtrungun-de25-760b5e4_96mhz_timing_fix.zip` contains the RBF and 7 MRAs. The Quartus file trace and timing reports are in `release/de25-rungun-760b5e4_96mhz_timing_fix`.

SDRAM read setup and hold were **+0.423 ns** and **+1.425 ns**. SDRAM write setup and hold were **+1.203 ns** and **+1.078 ns**.

### narc_96mhz_timing_fix

Rebuilt at 96 MHz with the SDRAM input setup checked on the controller’s later read edge and hold checked against the next burst word. Passed with **+0.127 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jtnarc-de25-760b5e4_96mhz_timing_fix.zip` contains the RBF and 12 MRAs. The Quartus file trace and timing reports are in `release/de25-narc-760b5e4_96mhz_timing_fix`.

SDRAM read setup and hold were **+0.407 ns** and **+1.465 ns**. SDRAM write setup and hold were **+1.709 ns** and **+1.056 ns**.

## 112 MHz CPS3 timing

The later burst capture edge improved CPS3 SDRAM read setup by one 112 MHz cycle. The DE25 CPS3 constraint also defines the clock on the registered VS signal that clocks `mmr_ok`. TimeQuest's maximum clock period is shorter than one video frame, so the constraint models every master rising edge as a possible VS edge. TimeQuest then timed the previously unconstrained paths.

### cps3_112mhz_timing_fix

Rebuilt at 112 MHz with a constraint for the later SDRAM read edge and the registered VS clock, SDRAM I/O packing assignments, and a forwarded HDMI output delay. Completed Quartus compilation and still failed timing. **-1.119 ns** on `Setup 'core|game_clocks_outclk3'`, **-0.438 ns** on `Setup 'DE25_HDMI_NATIVE'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-cps3-760b5e4_112mhz_timing_fix`.

Quartus rejected `FAST_INPUT_REGISTER` in the core QIP and stopped processing that file. The retry places the I/O assignments in the DE25 project settings.

### cps3_112mhz_io_timing_fix

Rebuilt at 112 MHz with a constraint for the later SDRAM read edge and the registered VS clock, plus SDRAM I/O packing and HDMI output-delay assignments in the DE25 project settings. Completed Quartus compilation and still failed timing. **-0.608 ns** on `Setup 'DE25_HDMI_NATIVE'`, **-0.507 ns** on `Hold 'core|game_clocks_outclk3'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-cps3-760b5e4_112mhz_io_timing_fix`.

### cps3_112mhz_delay_timing_fix

Rebuilt at 112 MHz with programmable SDRAM input delay, a larger HDMI clock output delay, and Quartus High Performance Effort. Completed Quartus compilation and still failed timing. **-0.546 ns** on `Setup 'DE25_HDMI_NATIVE'`. No release ZIP. The Quartus file trace and timing reports are in `release/de25-cps3-760b5e4_112mhz_delay_timing_fix`.

SDRAM read setup and hold were **+1.654 ns** and **+0.178 ns**. SDRAM write setup and hold were **+0.731 ns** and **+0.215 ns**.

### cps3_112mhz_hdmi_timing_fix

Testing the minimum nonzero delay on the HDMI data and sync output pins triggered a Quartus internal error while packing output registers. The build stopped before signoff. The log and file trace are in `release/de25-cps3-760b5e4_112mhz_hdmi_timing_fix`. The CPS3 trial patches are archived under `release/de25_cps3_closure`, `release/de25_cps3_project_io`, `release/de25_cps3_pad_delays`, and `release/de25_cps3_hdmi_data`.

### cps3_112mhz_rxdelay_timing_fix

Rebuilt at 112 MHz with the previous SDRAM and FPGA pad settings. The ADV7513 samples both HDMI routes 1.2 ns later, and TimeQuest models the same delay for setup and hold. Passed with **+0.726 ns setup** and **+0.000 ns hold**. The verified ZIP `release/jtcps3-de25-760b5e4_112mhz_rxdelay_timing_fix.zip` contains the RBF and 17 MRAs. The Quartus file trace and timing reports are in `release/de25-cps3-760b5e4_112mhz_rxdelay_timing_fix`.

Direct HDMI setup improved from **−0.546 ns** to **+0.727 ns**, with **+1.172 ns** hold. Scaled HDMI has **+16.164 ns** setup and **+16.597 ns** hold. SDRAM read setup and hold were **+1.654 ns** and **+0.178 ns**. SDRAM write setup and hold were **+0.726 ns** and **+0.215 ns**. The overall 0 ns hold is on internal clocks. Direct and scaled HDMI still need a DE25 board test.
