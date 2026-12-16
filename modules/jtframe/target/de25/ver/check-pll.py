"""Check the actual Agilex primitive parameters and relocatable QIP dependencies."""
import re
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "hdl"
# Expected DE25 game and reference rates in Hz.
families = {
    "pll5000": (40_000_000, 50_000_000),
    "pll5369": (42_954_545, 50_000_000), "pll6000": (48_000_000, 50_000_000),
    "pll6125": (49_000_000, 50_000_000), "pll6144": (49_152_000, 49_152_000),
    "pll6293": (50_349_600, 50_349_600), "pll6671": (53_368_000, 53_368_000),
    "pll6443": (51_543_210, 50_000_000),
    "pll7000": (56_000_000, 50_000_000), "pll7159": (57_272_727, 50_000_000),
}
profiles = set(families) | {"pll_platform"}
assert {p.parent.relative_to(root).as_posix()
        for p in root.glob("pll*/**/pll.qip")} == profiles

for name in sorted(profiles):
    folder = root / name
    qip = (folder / "pll.qip").read_text()
    deps = re.findall(r'\[file join \$::quartus\(qip_path\) "([^"]+)"\]', qip)
    assert deps and all((folder / p).is_file() for p in deps), name
    assert [p for p in deps if p.endswith(".v")] == ["pll.v"], name
    text = (folder / "pll.v").read_text()
    assert "tennm_ph2_iopll #(" in text, name

    def value(parameter):
        match = re.search(r"\." + parameter + r"\((?:\d+'d)?(\d+)\)", text)
        assert match, (name, parameter)
        return int(match[1])

    if name == "pll_platform":
        reference = 50_000_000
        outputs = [100_000_000, 24_576_271, 25_217_391]
        phases = [0] * len(outputs)
    else:
        rate, reference = families[name]
        outputs = [rate, rate, rate / 2, 2 * rate, 2 * rate, rate, 2 * rate]
        phases = [0, 5500, 0, 0, 5500, 5e11 / rate, 2.5e11 / rate]
        if name == "pll6293":
            phases[1] = 5275
        if name == "pll6671":
            phases[1] = 5143
        if name == "pll7000":
            phases[5] += 3000
    assert value("ref_clk_0_freq") == reference, name
    assert value("fb_clk_fractional_div_den") == 1, name
    phase_step = 1e12 / (8 * value("vco_clk_freq"))
    for i, (frequency, phase) in enumerate(zip(outputs, phases)):
        actual_frequency = value(f"out_clk_{i}_freq")
        actual_phase = value(f"out_clk_{i}_phase_ps")
        assert abs(actual_frequency - frequency) <= 2, (name, i, frequency, actual_frequency)
        assert abs(actual_phase - phase) <= (phase_step + 1 if phase else 0), (
            name, i, phase, actual_phase)
print(f"PASS {len(families)} DE25 game PLLs and platform IOPLL frequencies, phases and QIP dependencies")
