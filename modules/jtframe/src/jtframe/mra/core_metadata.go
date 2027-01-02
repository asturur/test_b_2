// SPDX-License-Identifier: GPL-3.0-or-later

package mra

import (
	"fmt"
	"path/filepath"
	"slices"

	"jotego/jtframe/common"
	"jotego/jtframe/xmlnode"
)

// CoreROMInfo describes one bitstream shared by multiple MRA sets.
// Name and DIPDefaults are empty when there is no unambiguous default.
type CoreROMInfo struct {
	Name, DIPDefaults  string
	ROMSize, NVRAMSize int
}

// ReadCoreROMInfo measures the sets selected by the core's MRA configuration.
// If mods is supplied, fill it with binary core settings keyed by set name.
// Read custom.xml first so its definitions override the stock machines.
func ReadCoreROMInfo(core string, mods map[string][]byte) (CoreROMInfo, error) {
	cfg, err := ParseTomlFile(core)
	if err != nil {
		return CoreROMInfo{}, err
	}
	args := Args{Core: core, SkipROM: true, SkipPocket: true, Nodbg: true}
	seen := make(map[string]bool)
	var meta CoreROMInfo
	var parent, exact *MachineXML
	parents := 0
	for _, path := range slices.Backward(collect_xml_paths(common.MakeJTpath("doc", "mame.xml"))) {
		ex, err := NewExtractor(path)
		if err != nil {
			return CoreROMInfo{}, err
		}
		defer ex.Close()
		for {
			m, err := ex.Extract(cfg.Parse)
			if err != nil {
				return CoreROMInfo{}, fmt.Errorf("%s: %w", path, err)
			}
			if m == nil {
				break
			}
			if seen[m.Name] || skip_game(m, cfg, &args) {
				continue
			}
			seen[m.Name] = true
			if mods != nil {
				cfg.addCoreMods(core, m, mods)
			}
			rename_rom_regions(cfg.ROM.Regions, m.Rom, m)
			size, err := layout_rom(nil, m, cfg, &args)
			if err != nil {
				return CoreROMInfo{}, fmt.Errorf("%s: %w", m.Name, err)
			}
			meta.ROMSize = max(meta.ROMSize, size)
			meta.NVRAMSize = max(meta.NVRAMSize, len(nvram_defaults(m, cfg, core)))
			if m.Name == core {
				exact = m
			}
			if is_main(m, cfg) {
				parent = m
				parents++
			}
		}
	}
	if len(seen) == 0 {
		return CoreROMInfo{}, fmt.Errorf("no MRA sets for core %s", core)
	}
	// A clone listed in parse.main_setnames is an additional main release,
	// not a preference over other main games. Never pick by XML order.
	if exact == nil && parents == 1 {
		exact = parent
	}
	if exact != nil {
		meta.Name = mra_name(exact, cfg)
		calc_DIP_bits(exact, cfg.Dipsw)
		meta.DIPDefaults = dip_file_text(make_switches(new(xmlnode.XMLNode), exact, cfg, &args))
	}
	return meta, nil
}

func (cfg Mame2MRA) addCoreMods(core string, m *MachineXML, mods map[string][]byte) {
	overrule_mame_definitions(m, cfg.Global.Overrule)
	var mod coreMOD
	mod.encode_settings(m, cfg)
	mods[m.Name] = mod.bytes()
	// Patch variants inherit the stock machine's core settings.
	for _, version := range collect_alt_versions(m, cfg) {
		mods[patch_variant_setname(m.Name, version)] = mods[m.Name]
	}
	// Generated patch sources are separate from inline TOML patches.
	for _, source := range cfg.ROM.Patch_sources {
		if source.Altversion == "" {
			continue
		}
		_, manifest := source.asset_paths(m.Name)
		if common.FileExists(filepath.Join(filepath.Dir(TomlPath(core)), manifest)) {
			mods[patch_variant_setname(m.Name, source.Altversion)] = mods[m.Name]
		}
	}
}
