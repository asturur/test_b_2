#!/usr/bin/env python3
"""Copy a generated DE25 project and its source files into release/."""
import argparse
import re
from pathlib import Path
from shutil import copy2, copytree

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("core", help="core name, e.g. gng")
parser.add_argument("--output", type=Path, help="standalone project directory")
args = parser.parse_args()

target = Path(__file__).resolve().parent
root = target.parents[3]
project = root / "cores" / args.core / "de25"
qip = project / "files.qip"
if not qip.is_file():
    parser.exit(1, f"Generate the project first with jtcore {args.core} -t de25\n")

qpf, = project.glob("*.qpf")
qsf = qpf.with_suffix(".qsf")
settings = qsf.read_text()
# A container may have generated the project under a different checkout path.
match = re.search(r'^set_global_assignment -name SEARCH_PATH "(.+)/modules/jtframe/hdl/inc"$',
                  settings, re.MULTILINE)
if not match:
    parser.exit(1, f"Regenerate {qsf.name} with jtcore {args.core} -t de25\n")
build_root = Path(match[1])
dest = args.output or root / "release" / (qpf.stem + "-de25")
dest.mkdir(parents=True, exist_ok=True)

# Keep the board layout and the generated game wrapper next to the QPF.
layout = [
    (project, Path(".")),
    (target / "hdl", Path(".")),
    (target / "syn", Path("constraints")),
    (root, Path("src")),
]
assignments = []
source_folders = set()
include_sources = []
for line in qip.read_text().splitlines():
    command, name_flag, file_type, filename = line.split(maxsplit=3)
    source = root / Path(filename).relative_to(build_root)
    for directory, prefix in layout:
        if directory in source.parents:
            relative = prefix / source.relative_to(directory)
            break
    output = dest / relative
    output.parent.mkdir(parents=True, exist_ok=True)
    copy2(source, output)
    if file_type in ("VERILOG_FILE", "SYSTEMVERILOG_FILE", "VHDL_FILE"):
        source_folders.add((source.parent, output.parent))
        include_sources.append((source, output))
    assignments.append(f"{command} {name_flag} {file_type} [file join $::quartus(qip_path) {{{relative}}}]")

# Quartus resolves local HDL includes beside the including file, including
# files owned by another core or a submodule in the generated source list.
for folder, output in source_folders:
    for pattern in ("*.vh", "*.svh", "*.inc", "*.vhdinc"):
        for header in folder.glob(pattern):
            copy2(header, output / header.name)
# Some Verilog sources include .v or .sv files, occasionally via a relative
# path. Preserve that layout and follow includes in the included files too.
include_directive = re.compile(r'^\s*`include\s+"([^"]+)"', re.MULTILINE)
seen = set()
while include_sources:
    source, output = include_sources.pop()
    if (source, output) in seen:
        continue
    seen.add((source, output))
    for name in include_directive.findall(source.read_text(encoding="latin-1")):
        header = (source.parent / name).resolve()
        if not header.is_file():
            continue  # Generated files and the global include search path follow below.
        header_output = (output.parent / name).resolve()
        if not header_output.is_relative_to(dest.resolve()):
            raise ValueError(f"Include {name} in {source} would escape the export")
        header_output.parent.mkdir(parents=True, exist_ok=True)
        copy2(header, header_output)
        include_sources.append((header, header_output))
(dest / "ip").mkdir(exist_ok=True)
for name in ("create_mister_hps.tcl", "hps.tcl", "hps_inputs.tcl", "prepare_hps.tcl"):
    copy2(target / "syn/ip" / name, dest / "ip")
clock_root = build_root / "modules/jtframe/target/de25/hdl"
clock_qip = re.compile(r'^set_global_assignment -name QIP_FILE "('
                       + re.escape(str(clock_root)) + r'/pll[^"]*/pll\.qip)"$',
                       re.MULTILINE)


def copy_pll(match):
    relative = Path(match[1]).relative_to(clock_root)
    folder = dest / relative.parent
    folder.mkdir(parents=True, exist_ok=True)
    for source in (target / "hdl" / relative.parent).iterdir():
        if source.is_file():
            copy2(source, folder)
    return f'set_global_assignment -name QIP_FILE "{relative.as_posix()}"'


settings = clock_qip.sub(copy_pll, settings)
(dest / "sys").mkdir(exist_ok=True)
for name in ("sys.tcl", "sys_top.sdc"):
    copy2(target / "hdl/sys" / name, dest / "sys")
(dest / "constraints").mkdir(exist_ok=True)
for script in (target / "syn").glob("*.tcl"):
    copy2(script, dest / "constraints")
copy2(target / "syn/sdram_clk.sdc", dest / "constraints")
(dest / "include").mkdir(exist_ok=True)
for pattern in ("*.inc", "*.vh", "jtframe_game_instance.v"):
    for header in (root / "modules/jtframe/hdl/inc").glob(pattern):
        copy2(header, dest / "include")
for header in (project.parent / "hdl").glob("*.vh"):
    output = dest / "src" / "cores" / args.core / "hdl" / header.name
    output.parent.mkdir(parents=True, exist_ok=True)
    copy2(header, output)
for pattern in ("*.hex", "*.bin", "*.mem", "*.inc", "*.vh", "*.svh", "*.uc"):
    for asset in project.glob(pattern):
        if asset.is_file():
            copy2(asset, dest / asset.name)

frame = build_root / "modules/jtframe"
settings = settings.replace(f'"{frame}/hdl/inc"', '"include"')
settings = settings.replace(f'"{frame}/target/de25/hdl/sys/', '"sys/')
settings = settings.replace(f'"{frame}/target/de25/syn/ip/', '"ip/')
settings = settings.replace(f'"quartus_sh:{frame}/target/de25/syn/ip/', '"quartus_sh:ip/')
settings = settings.replace(f'"{frame}/target/de25/syn/', '"constraints/')
settings = settings.replace(f'"{build_root}/cores/{args.core}/hdl"', f'"src/cores/{args.core}/hdl"')
(dest / "files.qip").write_text("\n".join(assignments) + "\n")
(dest / qsf.name).write_text(settings)
copy2(qpf, dest)
copytree(target / "scripts", dest / "scripts", dirs_exist_ok=True)
copy2(target / "THIRD_PARTY_NOTICES.md", dest)
print(dest / qpf.name)
