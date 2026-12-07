# DE25 horizontal resize and scan doubler

Status as of 2026-12-03. The arithmetic optimization is on the DE25 branch
in commit `6eb80ea`. The fixed-divider and left-anchored designs are scratch experiments.
The centered fixed-divider design is the candidate to keep once the core
configurations describe their pixel cadence reliably.

## What was measured

The Quartus Prime Pro 25.3.1 fixture used the DE25 Agilex 5 device, a
256-pixel active line, 24-bit RGB, a 96 MHz video clock constraint, and CRT
controls exposed as inputs. The fixed-divider fits used eight master clocks
per input pixel. The table reports Quartus's ALMs needed after placement
for the isolated video path.

| Design | Synthesis estimate (ALMs) | Placed ALMs needed | M20Ks |
| --- | ---: | ---: | ---: |
| Scan doubler alone | 531 | 232 | 1 |
| Scan doubler followed by the separate MiSTer retimer | 749 | 346 | 3 |
| Combined reader before arithmetic optimization | 812 | 537 | 1 |
| Combined reader with arithmetic optimization | 772 | 516 | 1 |
| Combined reader with a shared playback counter | 815 | 525 | 1 |
| Shared playback counter and shared blanking/sync comparisons | 815 | 520 | 1 |
| Fixed divider, shared capture and playback timing, centered | 707 | 405 | 1 |
| Fixed divider, shared capture and playback timing, left-anchored | 673 | 373 | 1 |

The exact-width line buffer fits in one M20K in every row. That saving is
independent of combining the reader and retimer. The separate reference fit
allocated two more M20Ks, one for its pixel FIFO and one for its sync delay.
The design comparison credits the independently removable block to both
approaches, leaving one additional M20K saved by combining. The separate
reference with that independent saving still needs its own fit for a direct
comparison.

## How the trials work

- The arithmetic optimization shares the signed offset for the two picture
  edges. It reuses the phase subtraction's borrow to decide when to emit a
  pixel and reuses the counter increments to detect the end of replay.
  Icarus matched the original outputs across 387,203 clocks.
- The shared-counter trials hold line boundaries in pixels for plain
  replay and in master-clock ticks for resizing. Selecting between those two
  representations costs logic at each captured boundary. Both trials
  matched the original across 1.56 million clocks, including odd and
  alternating input pixel intervals.
- The fixed-divider trial represents both capture and playback in
  master-clock ticks. It captures the actual active and sync edges and
  measures the full line period. Ordinary replay uses the known pixel
  period. Doubling adds a second pixel enable halfway through that period
  and replays the line twice. Resizing uses the same timestamps and a phase
  accumulator to distribute pixels across the adjusted active interval.
  Simulation matched the current design across 5.48 million clocks with
  nine fixed divisors and the five standard JTFRAME clock configurations.
- The left-anchored variant fixes the first active pixel and applies the
  whole width change to the right edge. Expansion stops at the available
  front porch, preserving one native pixel period before sync where the
  source supplies that margin. Simulation verified both scan rates,
  expansion and shrink, porch limiting, and the native HDMI input.

Before adopting the centered fixed-divider reader, verify the resolved
divider for each core. CPS3 and Nemesis declare integer ratios through
`JTFRAME_HSIZE_DIV`. NGP and NGPC use alternating intervals at the native
pixel rate and need a cadence description and replay comparison of their
own. The isolated fixture measures area. Whole-core routing and hardware
video checks belong to the integration step.

## Local experiment files

These are temporary locations on the development machine. Each fixture
directory contains the Quartus project and its reports.

- Arithmetic and separate references are in `/tmp/de25-crt-cost.PzyTb9`.
- Shared playback variants are in `/tmp/de25-shared-replay.CGT86m`.
- Centered fixed-divider RTL and simulation are in
  `/tmp/de25-fixed-replay.jVM1CT`, with Quartus reports under `fit/`.
- Left-anchored RTL, simulation, and reports are in
  `/tmp/de25-left-anchor.wqUzB4`.
