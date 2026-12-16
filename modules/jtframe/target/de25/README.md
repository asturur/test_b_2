# DE25-Nano

From a configured JTFRAME checkout, generate the Ghosts ’n Goblins synthesis project with
`DE25_PLATFORM_INPUTS` unset.

```sh
jtcore gng -t de25
```

The generated project is `cores/gng/de25/jtgng.qpf`. Its `files.qip` lists the HDL in the checkout. GNG uses the JT12 submodule and its JT49 submodule.

To make a standalone copy, run this from the repository root:

```sh
modules/jtframe/target/de25/copy-project.py gng
```

The standalone source directory is `release/jtgng-de25/`. It contains the
selected clocks, sources, project settings, HPS recipe and packaging tools.
Run the Quartus flow from inside the exported directory. Set
`DE25_PLATFORM_INPUTS` to the absolute path of the board inputs described
below. The project's pre-flow hook prepares the HPS IP.

```sh
quartus_sh --flow compile jtgng
```

The exported `scripts/` contains the same timing gate and HPS-first
converter used by the normal runner.

The board sources come from MiSTer-DE25-Nano revision `4b2aef2cd3656099155e87fe2468ae80a3db83de`. The `hdl/sys/sys_top.sv` file defines the active top, `de25_mister_top`. It instantiates the JTFRAME `emu` on the shared framework's 46-bit HPS bus. The standalone copy’s `sys/` contains the DE25 target’s local MiSTer framework sources. The manifest selects the framework modules used by the persona. The OSD incorporates the platform's Menu patches 0006, 0007 and 0009 through 0011.

Direct Video uses the CRT path. Scan doubling replays each game line twice, and CRT horizontal scaling changes the read cadence of that same line buffer. Scanlines are available at 0%, 25%, 75%, and 100% dimming. ASCal takes the source before these CRT effects. The optional 480i converter retains its own timing controls.

## Game clocks

The QSF resolves the effective JTFRAME clock macros into a game QIP in
`hdl/pllNNNN/` and the fixed platform QIP in `hdl/pll_platform/`. Each
`pll.v` instantiates the Agilex 5 IOPLL primitive directly. The QIP includes
the associated timing constraints and parameter files. Standalone exports
copy the selected PLL files beside the project. Normal builds use the checked-in
PLL files and generate the HPS system. `JTFRAME_PLL_TUNE` stops project
generation.

| Family | Game clock (MHz) | Reference | Normal SDRAM shift (ps) |
|---|---:|---|---:|
| pll5000 | 40 | Fixed 50 MHz | 5500 |
| pll5369 | 42.954545 | Fixed 50 MHz | 5489 |
| pll6000 (default) | 48 | Fixed 50 MHz | 5512 |
| pll6125 | 49 | Fixed 50 MHz | 5510 |
| pll6144 | 49.152 | Si5332 | 5496 |
| pll6293 | 50.349600 | Si5332 | 5497 |
| pll6443 | 51.543210 | Fixed 50 MHz | 5479 |
| pll6671 | 53.368 | Si5332 | 5499 |
| pll7000 | 56 | Fixed 50 MHz | 5506 |
| pll7159 | 57.272727 | Fixed 50 MHz | 5506 |

`JTFRAME_PLL` selects one folder per clock family. Each PLL provides SDRAM
clocks at the base and doubled rates. `JTFRAME_SDRAM96` selects the doubled
rate in HDL. `JTFRAME_180SHIFT` selects the corresponding half-period IOPLL
output, the Agilex 5 equivalent of the clock MiSTer forwards through
`altddio_out`. The normal shifts come from the board recipe's 5500 ps request.

The platform uses its own fixed CLOCK0_50 IOPLL for the HPS bridge, stereo
audio and scaled HDMI. Quartus generated 100000000, 24576271 and 25217391 Hz
respectively for the collaborator's 100, 24.576 and 25.175 MHz requests.
With 800×525 totals, the scaled pixel clock gives 60.041 frames/s. The audio
divider gives 48,000.53 or 96,001.06 samples/s.
MiSTer uses separate pll_audio and reconfigurable pll_hdmi assets. The DE25
scaler runs a fixed 640×480 raster. Direct Video switches the ADV7513 to the
native video clock and unscaled OSD data. Runtime HDMI PLL retuning and VRR
are outstanding platform differences.

On a Rev. B board the Si5332B OUT0 feeds `CLOCK1_50`. A persona that needs this output first measures it against the fixed `CLOCK0_50`. If a previous core or loader has already supplied the requested frequency, startup can proceed without register writes. Otherwise the FPGA needs the U24-to-GPIO1 I²C bridge. The upstream Menu reads the chip over this bridge. [Upstream board wiring and measurements](https://github.com/ahmadexp/MiSTer-DE25-Nano/blob/4b2aef2cd3656099155e87fe2468ae80a3db83de/mister-de25/SI5332B.md)

The programmer reads the existing routing and derives the VCO frequency from the 50 MHz OUT1 integer divider. It programs the inactive bank of a powered fractional divider available to OUT0, then switches OUT0 to that divider. Startup requires a supported divider ratio and three successive 1 ms measurements within 2 kHz of the requested reference. The game and SDRAM wait for the game IOPLL to lock. A board with incompatible factory routing or both fractional dividers powered down needs an independently prepared clock configuration. The register sequence has been simulated. The factory divider settings and actual clock on a Rev. B unit still need hardware verification. [Si5332 reference manual, sections 7 and 11](https://www.skyworksinc.com/-/media/Skyworks/SL/documents/public/reference-manuals/si5332-rm.pdf)

## Building the FPGA image

Source generation runs without Quartus. Fitting uses Quartus Pro 25.3.1
patch 1.02 with the Agilex 5 backend, the licensed Rev. B GHRD and the
matching FDCD HPS partition. The runner checks the full setup/hold constraint
verdict, all timing summary entries and the HPS I/O hash before packaging.

## GNG resolution and reset validation

The DE25 sources include the Quartus compatibility fixes, related game/SDRAM
clock constraints, synchronized PLL-lock release, and explicit video-counter
state used in the validated GNG project. The video query now reports 256x224.
The separate CLOCK1 reference/startup path remains available for other cores.

Run the counter and reset simulations with Icarus Verilog and Python 3:

```sh
modules/jtframe/target/de25/ver/test-video-reset.sh
```

The [GNG JTAG test](ver/gng-jtag/README.md) documents the three successful
reset/start cycles, the coin-pulse correction, and the limits of that hardware
test. Its read-only input diagnostics are opt-in with
`jtcore gng -t de25 -d DE25_GNG_DIAGNOSTICS`.

## Compiler container and release ZIP

`jtcore25.df` extends the amd64 `jotego/jtcore-base` image. Stage the
validated Quartus Pro 25.3.1 patch 1.02 installation with Agilex 5 device
support under `$QUARTUS_INSTALL/25.3.1`, then build from the repository root.

```sh
QUARTUS_INSTALL=/path/to/altera modules/jtframe/devops/build-dockers.sh --jtcore25
```

Supply the Quartus license server at runtime through `LM_LICENSE_FILE`.
Mount the DE25 Platform V2 QDB and bootloader as
`DE25_PLATFORM_INPUTS` for the build. Use the pristine
Rev. B Terasic GHRD as `terasic-ghrd/` in the inputs directory or set
`DE25_GHRD` to its separately mounted directory. The inputs directory uses
the following filenames.

- `de25_mister_hps_fdcd_synth.qdb`
- `u-boot-spl-dtb.hex`

With the checkout mounted at `/jtcores`, run
`/jtcores/modules/jtframe/devops/xjtcore.sh gng de25` as the image command.
The shared runner uses `jtutil seed` for the Quartus build. The DE25 Quartus
project prepares the HPS system in its pre-flow hook. DE25 uses the shared
timing policy, including `--nosta` for test builds. Its converter records the
runtime RBF's HPS I/O hash and checksum for the board loader. The selected RBF
and its sidecars land in
`release/de25/`, with MRAs under `release/mra/`,
ready for the same release artifact upload used by MiSTer.

In **Compile selected cores**, select the **Quartus version for DE25 builds**.
The default 25.3.1 uses `andreabogazzi/jtcore25:latest` and the FDCD QDB.
Quartus 26.3 uses `andreabogazzi/jtcore263:latest` and the AE17 QDB.
Both choices use the `ALTERA_LICENSE` Actions secret.

The runner reads the selected QDB from this directory and its matching Menu V2
HPS I/O hash from `scripts/`. It verifies the QDB's SHA-256 before building and
checks the finished RBF against the expected HPS I/O hash before publishing the
workflow artifact.

## Digital platform verification

Run `ver/test-platform.sh` with Icarus Verilog, NVC (VHDL 2008) and Python 3.
The Direct Video test sends the HPS configuration transaction, switches the HDMI
clock in both directions and checks native sync, blanking and pixels. On the
selected top, `de25_mister_top`, native video passes through sync correction,
scanlines and the native OSD. A framebuffer request selects scaled HDMI. The
scaled path captures video through the Avalon framebuffer, applies the programmed
aspect window and composites the HDMI OSD after scaling. The scaler test uses
the target's VHDL and a burst-memory model. One output frame contains 288,000
source pixels and 19,200 border pixels in its 640×480 active area.

The HPS file-I/O test reads all 1,024 OSD bytes, sends MRA mod, volume
and DIP bytes and compares the direct and DDR-backed download streams with
the same 13-byte ROM. Main gives the byte length of a DDR-backed transfer
without sending data words. The target selects the eight-bit file-I/O path
across all core configurations. Source generation rejects an explicit 16-bit
`JTFRAME_MR_FASTIO` setting because the current ROM and NVRAM interfaces
only carry one byte per write. The file-I/O receiver advances the final address
only if it received a data word. The warm-reset test checks the idle HPS
acknowledgement from FPGA power-up and its three-clock delay on a live request.

The tests also cover host framebuffer descriptors, polyphase coefficients,
scaled shadowmask processing and framebuffer bypass, 48/96 kHz stereo
serialization, the ADV7513 I²C register writes on both rate transitions,
attenuation, filter programming, resolution
queries, synchronized reset release and seven Si5332 startup cases. The physical
transmitter, clock source, SDRAM and HPS software are outside those simulations.

Normal DE25 release generation builds the MRA before source selection because
some cores generate Verilog ROM headers during MRA conversion. Beta builds use
the target's effective beta settings for both the MRA and the FPGA. The standalone
export includes selected Verilog includes, memory initialization files and both
FX68K microcode ROMs for cores using that CPU.

The DE25 configuration audit exercised 95 core configurations. The PLL source
selection check covers all eight families with each of the four SDRAM macro
combinations. The longest release OSD string used 841 of 1,024 bytes.

The platform still has digital differences from MiSTer. The scaled HDMI mode
has fixed totals. Arbitrary HDMI mode programming, VRR, Linux indexed-framebuffer
palette fetch, optional HPS ALSA playback and per-mode colorimetry still need
platform work. The active board shell also ties the seven MiSTer user-port
inputs high. The target disables the optional DB15 controller. Mapping that
expansion to physical Rev. B pins is a separate digital I/O gap. Physical VGA
and analog-only options are deferred. Rev. B testing
is needed for cold and warm Si5332 transitions, SDRAM at 96/112 MHz, HDMI sink
reacquisition in both directions, audio-rate changes, and loading representative
MRAs and ROMs through Main.

### Quartus observations

Quartus Pro 25.3.1 patch 1.02 fitted both the native and scaled HDMI clock
paths. The accepted 1942 fixed-clock build had +0.447 ns worst setup slack,
+1.596 ns forwarded SDRAM setup slack and +0.000 ns worst hold slack across
87 timing checks. The final GNG build, including the HPS warm-reset and
DDR ROM-length changes, passed 87 checks with +0.380 ns setup, +1.549 ns
SDRAM setup and +0.000 ns hold. The Pac-Land build with the scaled shadowmask and fixed
platform PLL site had +0.126 ns setup, +0.485 ns SDRAM setup and +0.000 ns
hold across 83 checks. Direct and scaled HDMI output setup slacks were
+3.429 and +13.478 ns on that Pac-Land build.

The required HPS I/O hash for these builds is
`FDCDD4C99876BAE3D17BB5B0AF4A4C7B7D55B2CE17D05C535A5BF69DD7DE930B`.
An earlier Pac-Land fit passed timing but generated a different HPS I/O hash
when Quartus placed the infrastructure PLL in the HPS LPDDR tile. The Rev. B
pin constraints now keep that PLL at the accepted baseline site
`IOPLL_X63_Y0_N91`. The packaging gate still checks each image independently.

The normal Wardner and CPS3 runs selected 56 MHz half-period and 112 MHz
half-period SDRAM clocks respectively. Both stopped during synthesis on the
legacy M9K hint in `jtframe_rpwp_ram.v`. The 56 MHz isolated fit produced
28, 56 and 112 MHz clocks and a forwarded 56 MHz clock with its rising edge
at 8.928 ns in TimeQuest.
