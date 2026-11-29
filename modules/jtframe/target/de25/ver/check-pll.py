"""Check the actual Agilex primitive parameters and relocatable QIP dependencies."""
import re
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "syn" / "pll"
# Expected DE25 game rate (Hz) and realized normal SDRAM phase (ps).
families = {
    "pll5369": (42_954_544, 5502), "pll6000": (48_000_000, 5512),
    "pll6125": (49_000_000, 5501), "pll6144": (49_152_000, 5496),
    "pll6293": (50_349_600, 5497), "pll6671": (53_368_000, 5499),
    "pll7000": (56_000_000, 5501), "pll7159": (57_272_720, 5500),
}
profiles = set(families) | {
    "pll5369_96", "pll6000_96", "pll6000_180", "pll6000_96_180",
    "pll7000_96", "pll7000_180", "pll7000_96_180", "platform",
}
assert {p.name for p in root.iterdir() if p.is_dir()} == profiles

for name in sorted(profiles):
    folder = root / name
    qip = (folder / "clock.qip").read_text()
    deps = re.findall(r'\[file join \$::quartus\(qip_path\) "([^"]+)"\]', qip)
    assert deps and all((folder / p).is_file() for p in deps), name
    leaf, = (folder / p for p in deps if "_2100_" in p and p.endswith(".v"))
    text = leaf.read_text()

    def value(parameter):
        match = re.search(r"\." + parameter + r"\((?:\d+'d)?(\d+)\)", text)
        assert match, (name, parameter)
        return int(match[1])

    reference = 50_000_000
    if name == "platform":
        outputs = [100_000_000, 24_576_271, 25_217_391]
        phases = [0, 0, 0]
    else:
        family, *modes = name.split("_")
        rate, shift = families[family]
        ram = rate * (2 if "96" in modes else 1)
        if "180" in modes:
            shift = round(500_000_000_000 / ram)
        if family != "pll6000" and not (family == "pll7000" and "180" in modes):
            reference = rate
        outputs = [rate, ram, rate // 2, rate * 2]
        phases = [0, shift, 0, 0]
    assert value("ref_clk_0_freq") == reference, name
    for i, (frequency, phase) in enumerate(zip(outputs, phases)):
        assert value(f"out_clk_{i}_freq") == frequency, (name, i, frequency)
        assert value(f"out_clk_{i}_phase_ps") == phase, (name, i, phase)
print("PASS 15 DE25 game profiles and platform IOPLL frequencies, phases and QIP dependencies")
