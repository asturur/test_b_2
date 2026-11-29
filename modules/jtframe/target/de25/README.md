# DE25-Nano

From a configured JTFRAME checkout, generate the Ghosts ’n Goblins synthesis project with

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
On a machine with the licensed board inputs, prepare the HPS IP once from
inside the exported directory before opening the QPF or invoking Quartus.
The example uses GNG. Substitute the exported QPF stem for other cores.

```sh
export DE25_HPS_PARTITION_MODE=reuse
export DE25_HPS_PARTITION_QDB="$DE25_PLATFORM_INPUTS/de25_mister_hps_fdcd_synth.qdb"
export DE25_EXPECTED_HPS_IO_HASH_FILE="$DE25_PLATFORM_INPUTS/menu_v2.rbf.hps-io-hash"
cp -a "$DE25_GHRD" ip/terasic-ghrd
(cd ip && qsys-generate --upgrade-ip-cores terasic-ghrd/peripheral_subsys/ip/peripheral_subsys/sysid.ip)
(cd ip && qsys-script --quartus-project=../jtgng --rev=jtgng --script=create_mister_hps.tcl)
quartus_ipgenerate jtgng -c jtgng --parallel=off --run_default_mode_op
```

Use an absolute path for each board-input directory. The exported `scripts/`
contains the same timing gate and HPS-first converter used by the normal runner.

The board sources come from MiSTer-DE25-Nano revision `4b2aef2cd3656099155e87fe2468ae80a3db83de`. The `platform/de25_mister_menu_top.sv` file defines the active top, `de25_mister_top`. It instantiates the JTFRAME `emu` on the shared framework's 46-bit HPS bus. The standalone copy’s `sys/` contains the DE25 target’s local MiSTer framework sources. The manifest selects the framework modules used by the persona. The OSD incorporates the platform's Menu patches 0006, 0007 and 0009 through 0011. The clocked HQ2x output is declared as a register.

## Game clocks

The QSF resolves the effective JTFRAME clock macros into one game QIP and the
fixed platform QIP in `syn/pll/`. Each QIP owns its synthesis wrappers, IOPLL
primitive, generated constraint and parameter files. Standalone exports relocate
both complete profiles under `constraints/pll/`. An unavailable combination or
`JTFRAME_PLL_TUNE` stops project generation. Ordinary builds generate the HPS
system only.

| Family | MiSTer generated base (MHz) | MiSTer shifted base / doubled (ps) | DE25 base (MHz) | DE25 normal shift (ps) |
|---|---:|---:|---:|---:|
| pll5369 | 42.954545 | 0 / 5000 | 42.954544 | 5502 |
| pll6000 (default) | 48 | 5555 / −5034 | 48 | 5512 |
| pll6125 | — | — | 49 | 5501 |
| pll6144 | 49.147727 | 5549 / −4971 | 49.152 | 5496 |
| pll6293 | 50.347222 | 4965 / −5068 | 50.349600 | 5497 |
| pll6671 | 53.365384 | 5495 / −4954 | 53.368 | 5499 |
| pll7000 | 56 | 2232 / 4464 | 56 | 5501 |
| pll7159 | 57.272727 | 1984 / 4960 | 57.272720 | 5500 |

The MiSTer columns come from the Cyclone V primitive parameters. JTFRAME's
MiSTer software clock declarations for Pac-Land, OutRun and Volfied resolve
to 49.153840, 50.318176 and 53.391632 MHz respectively. DE25 uses the actual
Agilex output for its clock-dependent calculations. Its normal
manifest has no selector for the existing pll5369 assets. The pll6125 setting
appears in core configuration for SiDi128. DE25 frequencies come from the
generated Agilex primitives. The DE25 board recipe requests a 5500 ps SDRAM
offset. The table records the quantized shifts. The `_96` suffix doubles the
SDRAM and system rates. The `_180` suffix uses a half-period SDRAM output from
the IOPLL, equivalent to MiSTer's inverted DDR output.

The 48 MHz profiles use CLOCK0_50, retaining the fitted board baseline. At
56 MHz the fixed-reference Quartus trial produced exact 28/56/112 MHz outputs
and a 5506 ps normal shift. The external profile produced 5501 ps and supplies
the two normal-shift variants. Both 56 MHz half-period variants use CLOCK0_50.
The other families use CLOCK1_50 from Si5332B OUT0. All four game outputs
remain related to the forwarded SDRAM clock in TimeQuest.

The platform uses its own fixed CLOCK0_50 IOPLL for the HPS bridge, stereo
audio and scaled HDMI. Quartus generated 100000000, 24576271 and 25217391 Hz
respectively for the collaborator's 100, 24.576 and 25.175 MHz requests.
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
Mount the matching DE25 Platform V2 QDB, Menu I/O hash and bootloader as
`DE25_PLATFORM_INPUTS` for the build. DE25 owns the timing and HPS-first packaging scripts. Use the pristine
Rev. B Terasic GHRD as `terasic-ghrd/` in the inputs directory or set
`DE25_GHRD` to its separately mounted directory. The inputs directory uses
the following filenames.

- `de25_mister_hps_fdcd_synth.qdb`
- `menu_v2.rbf.hps-io-hash`
- `u-boot-spl-dtb.hex`

With the checkout mounted at `/jtcores`, run
`bash /jtcores/modules/jtframe/devops/xjtcore.sh gng de25` as the image command.
The runner builds the FPGA project, checks timing and the HPS I/O hash, and
writes `release/jtgng-de25-<commit>.zip`. The archive contains
`release/de25/jtgng.rbf`, its hash sidecars and the standard
`release/mra/` files generated by JTFRAME.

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
without sending data words. The file-I/O receiver advances the final address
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

The DE25 configuration audit exercised 95 core configurations. Fifteen standalone
clock selections cover the eight active combinations plus fixture selections for
the other prebuilt combinations. The longest release OSD string used 841 of
1,024 bytes. Source selection, fitted timing and physical operation represent
separate checks.

The platform still has digital differences from MiSTer. The scaled HDMI mode
has fixed totals. Arbitrary HDMI mode programming, VRR, Linux indexed-framebuffer
palette fetch, optional HPS ALSA playback and per-mode colorimetry still need
platform work. Physical VGA and analog-only options are deferred. Rev. B testing
is needed for cold and warm Si5332 transitions, SDRAM at 96/112 MHz, HDMI sink
reacquisition in both directions, audio-rate changes, and loading representative
MRAs and ROMs through Main.
