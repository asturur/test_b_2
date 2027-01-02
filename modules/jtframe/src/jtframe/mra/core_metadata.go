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

// SetFiles holds the per-game files available without the user's ROM archives.
type SetFiles struct {
	DIP, RAM, MOD []byte
}

// ReadCoreROMInfo measures the sets selected by the core's MRA configuration.
// If sets is supplied, fill it with the defaults keyed by set name.
// Read custom.xml first so its definitions override the stock machines.
func ReadCoreROMInfo(core string, sets map[string]SetFiles) (CoreROMInfo, error) {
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
			ram := nvram_defaults(m, cfg, core)
			if sets != nil {
				cfg.addSetFiles(&args, m, ram, sets)
			}
			rename_rom_regions(cfg.ROM.Regions, m.Rom, m)
			size, err := layout_rom(nil, m, cfg, &args)
			if err != nil {
				return CoreROMInfo{}, fmt.Errorf("%s: %w", m.Name, err)
			}
			meta.ROMSize = max(meta.ROMSize, size)
			meta.NVRAMSize = max(meta.NVRAMSize, len(ram))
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

func (cfg Mame2MRA) addSetFiles(args *Args, m *MachineXML, ram []byte, sets map[string]SetFiles) {
	overrule_mame_definitions(m, cfg.Global.Overrule)
	var mod coreMOD
	mod.encode_settings(m, cfg)
	files := SetFiles{MOD: mod.bytes(), RAM: ram}
	// make_switches also returns a fallback for machines without switches.
	// Only emit a file when the machine actually declares DIP defaults.
	root := new(xmlnode.XMLNode)
	calc_DIP_bits(m, cfg.Dipsw)
	make_switches(root, m, cfg, args)
	if defaults := get_dipsw_from_mra(root); defaults != "" {
		files.DIP = []byte(dip_file_text(defaults))
	}
	sets[m.Name] = files
	// Patch variants share the stock bitstream's EEPROM window. Extra save
	// space declared by MiSTer-only variants is outside that window.
	for _, version := range collect_alt_versions(m, cfg) {
		sets[patch_variant_setname(m.Name, version)] = files
	}
	// Generated patch sources are separate from inline TOML patches.
	for _, source := range cfg.ROM.Patch_sources {
		if source.Altversion == "" {
			continue
		}
		_, manifest := source.asset_paths(m.Name)
		if common.FileExists(filepath.Join(filepath.Dir(TomlPath(args.Core)), manifest)) {
			sets[patch_variant_setname(m.Name, source.Altversion)] = files
		}
	}
}
