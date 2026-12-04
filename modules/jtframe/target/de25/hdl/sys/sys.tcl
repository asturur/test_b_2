# Import the exact rev-B locations and I/O standards from Terasic's GHRD.
set reference_qsf [file normalize ip/terasic-ghrd/golden_top.qsf]
if {$de25_ghrd ne ""} {
    set reference_qsf [file join $de25_ghrd golden_top.qsf]
}

if {![file exists $reference_qsf]} {
    post_message -type error "Missing Terasic rev-B pin reference: $reference_qsf"
    return -code error
}

set pin_file [open $reference_qsf r]
set pin_text [read $pin_file]
close $pin_file

set target_pattern {^(CLOCK0_50|CLOCK1_50|CLOCK2_50|KEY|SW|LED|DRAM_|LPDDR4A_|HDMI_|FPGA_UART_|HPS_|FAN_ALERT_n)}

foreach line [split $pin_text "\n"] {
    set words [string trim $line]
    if {[llength $words] == 0} {
        continue
    }

    set assignment_command [lindex $words 0]
    if {$assignment_command ni {set_instance_assignment set_location_assignment}} {
        continue
    }

    set to_index [lsearch -exact $words -to]
    if {$to_index < 0 || $to_index + 1 >= [llength $words]} {
        continue
    }
    set target [lindex $words [expr {$to_index + 1}]]
    if {![regexp $target_pattern $target]} {
        continue
    }

    if {$assignment_command eq "set_location_assignment"} {
        set_location_assignment [lindex $words 1] -to $target
    } else {
        set name_index [lsearch -exact $words -name]
        set assignment_name [lindex $words [expr {$name_index + 1}]]
        set assignment_value [lindex $words [expr {$name_index + 2}]]
        set_instance_assignment -name $assignment_name $assignment_value -to $target
    }
}

# CPS3 runs the burst SDRAM and the native HDMI output at 112 MHz.
if {[get_current_revision] eq "jtcps3"} {
    set_instance_assignment -name FAST_INPUT_REGISTER ON -to {DRAM_DQ[*]}
    set_instance_assignment -name FAST_OUTPUT_REGISTER ON -to {DRAM_DQ[*]}
    set_instance_assignment -name FAST_OUTPUT_ENABLE_REGISTER ON -to {DRAM_DQ[*]}
    set_instance_assignment -name INPUT_DELAY_CHAIN 24 -to {DRAM_DQ[*]}
    set_instance_assignment -name OUTPUT_DELAY_CHAIN 15 -to HDMI_TX_CLK
    set_global_assignment -name OPTIMIZATION_MODE "HIGH PERFORMANCE EFFORT"
}

# The ADV7513 parallel input is source-synchronous with HDMI_TX_CLK. Pack the
# final registered pixel, data-enable, and sync stages into the Agilex I/O
# output registers so every core gets deterministic clock-to-output timing.
# The forwarded pixel clock itself remains on its dedicated clock route.
set_instance_assignment -name FAST_OUTPUT_REGISTER ON -to HDMI_TX_D[*]
set_instance_assignment -name FAST_OUTPUT_REGISTER ON -to HDMI_TX_DE
set_instance_assignment -name FAST_OUTPUT_REGISTER ON -to HDMI_TX_HS
set_instance_assignment -name FAST_OUTPUT_REGISTER ON -to HDMI_TX_VS

# Keep the infrastructure PLL at the FDCD baseline site. With CLOCK1 driving
# the game PLL, unconstrained placement can put the infrastructure PLL in
# the HPS LPDDR tile at X63/Y53 and change the HPS-first I/O configuration.
set_location_assignment IOPLL_X63_Y0_N91 -to {platform_clocks|infrastructure_pll|tennm_ph2_iopll}
