package require qsys 25.1

# Offline recipe. Set ref_mhz and base_mhz before running this script.
create_system de25_game_pll
set_project_property DEVICE_FAMILY "Agilex 5"
set_project_property DEVICE A5EB013BB23BE4SCS

add_instance system_pll altera_iopll 21.0.0
set_instance_parameter_value system_pll gui_reference_clock_frequency $ref_mhz
set_instance_parameter_value system_pll gui_number_of_clocks 7

# Unshifted base, half and doubled clocks, with separate SDRAM outputs.
set doubled [expr {$base_mhz * 2}]
set rates [list $base_mhz $base_mhz [expr {$base_mhz / 2}] $doubled $doubled $base_mhz $doubled]
set inverted_base_phase [expr {500000.0 / $base_mhz}]
if {$base_mhz == 56.0} {
    # Keep the following burst word away from the controller's read edge.
    set inverted_base_phase [expr {$inverted_base_phase + 3000}]
}
set shifted_base_phase 5500
if {$base_mhz == 50.3496} {
    # Give the base-rate SDRAM read more time while retaining write setup.
    set shifted_base_phase 5275
} elseif {$base_mhz == 53.368} {
    set shifted_base_phase 5143
}
set phases [list 0 $shifted_base_phase 0 0 5500 $inverted_base_phase [expr {500000.0 / $doubled}]]

add_interface refclk clock sink
set_interface_property refclk EXPORT_OF system_pll.refclk
add_interface reset reset sink
set_interface_property reset EXPORT_OF system_pll.reset
add_interface locked conduit end
set_interface_property locked EXPORT_OF system_pll.locked

for {set index 0} {$index < 7} {incr index} {
    set frequency [format %.6f [lindex $rates $index]]
    set_instance_parameter_value system_pll gui_output_clock_frequency$index $frequency
    set_instance_parameter_value system_pll gui_phase_shift$index [lindex $phases $index]
    add_interface outclk$index clock source
    set_interface_property outclk$index EXPORT_OF system_pll.outclk$index
}

save_system de25_game_pll.qsys
