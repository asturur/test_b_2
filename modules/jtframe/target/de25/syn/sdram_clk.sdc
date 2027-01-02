# Rev-B external timing from the DE25 Atari7800 port, using JTFRAME's
# forwarded game PLL clock. Values include the board flight-time mismatch.
set dram_clk [get_ports DRAM_CLK]
# This file is also sourced before the common asynchronous clock groups.
if {[get_collection_size [get_clocks -nowarn DE25_JT_SDRAM]] == 0} {
    set doubled 0
    set inverted 0
    set pll7000 0
    set rate96 0
    set rate112 0
    foreach_in_collection assignment [get_all_global_assignments -name VERILOG_MACRO] {
        set macro [lindex $assignment 2]
        if {[regexp {^JTFRAME_SDRAM96(=|$)} $macro]} { set doubled 1 }
        if {$macro eq "JTFRAME_MCLK=96000000"} { set rate96 1 }
        if {$macro eq "JTFRAME_MCLK=112000000"} { set rate112 1 }
        if {$macro eq "JTFRAME_PLL=jtframe_pll7000"} { set pll7000 1 }
        if {[regexp {^JTFRAME_180SHIFT=([0-9]+)$} $macro -> phase]} {
            set inverted [expr {$phase != 0}]
        }
    }
    set index [lindex {1 4 5 6} [expr {2 * $inverted + $doubled}]]
    set pll_out [get_pins [format {core|game_clocks|tennm_ph2_iopll|out_clk[%d]} $index]]
    create_generated_clock -name DE25_JT_SDRAM -source $pll_out $dram_clk

    # The doubled 96 MHz controllers also consume the data on the later edge
    # with the normal forwarded clock. Keep hold referenced to the next beat.
    set normal96 [expr {$doubled && !$inverted && $rate96}]
    set inverted112 [expr {$doubled && $inverted && $rate112}]
    if {$normal96 || ($inverted && ($doubled || $pll7000))} {
        set read_capture [get_keepers -nowarn {
            core|u_frame|u_board|u_sdram|u_sdram|dout[*]
            core|u_frame|u_board|u_sdram|u_sdram|dout[*]~DUPLICATE*
        }]
        if {$normal96 || $inverted112} {
            set burst_capture [get_keepers -nowarn {
                core|u_frame|u_board|u_sdram|u_sdram|u_io|dout[*]
                core|u_frame|u_board|u_sdram|u_sdram|u_io|dout[*]~DUPLICATE*
            }]
            set read_capture [add_to_collection $read_capture $burst_capture]
        }
        if {[get_collection_size $read_capture] > 0} {
            set read_dq [get_ports {DRAM_DQ[*]}]
            set_multicycle_path -setup -end -from $read_dq -to $read_capture 2
            set_multicycle_path -hold -end -from $read_dq -to $read_capture 0
        }
    }
}
set dram_ref [get_clocks DE25_JT_SDRAM]
set dq [get_ports {DRAM_DQ[*]}]
set dram_out [get_ports {
    DRAM_ADDR[*] DRAM_BA[*] DRAM_DQ[*] DRAM_LDQM DRAM_UDQM
    DRAM_WE_n DRAM_CAS_n DRAM_RAS_n DRAM_CKE DRAM_CS_n[*]
}]
set_input_delay  -clock $dram_ref -reference_pin $dram_clk -max  5.600 $dq
set_input_delay  -clock $dram_ref -reference_pin $dram_clk -min  2.400 $dq
set_output_delay -clock $dram_ref -reference_pin $dram_clk -max  1.600 $dram_out
set_output_delay -clock $dram_ref -reference_pin $dram_clk -min -1.100 $dram_out
set_false_path -to $dram_clk
