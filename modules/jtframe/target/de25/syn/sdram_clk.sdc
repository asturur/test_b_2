# Rev-B external timing from the DE25 Atari7800 port, using JTFRAME's
# forwarded game PLL clock. Values include the board flight-time mismatch.
set dram_clk [get_ports DRAM_CLK]
# This file is also sourced before the common asynchronous clock groups.
if {[get_collection_size [get_clocks -nowarn DE25_JT_SDRAM]] == 0} {
    set doubled 0
    set inverted 0
    foreach_in_collection assignment [get_all_global_assignments -name VERILOG_MACRO] {
        set macro [lindex $assignment 2]
        if {[regexp {^JTFRAME_SDRAM96(=|$)} $macro]} { set doubled 1 }
        if {[regexp {^JTFRAME_180SHIFT=([0-9]+)$} $macro -> phase]} {
            set inverted [expr {$phase != 0}]
        }
    }
    set index [lindex {1 4 5 6} [expr {2 * $inverted + $doubled}]]
    set pll_out [get_pins [format {core|game_clocks|tennm_ph2_iopll|out_clk[%d]} $index]]
    create_generated_clock -name DE25_JT_SDRAM -source $pll_out $dram_clk

    # At the doubled rate with a 180-degree forward clock, sdram64's
    # SHIFTED=0 read markers select the second controller edge after launch.
    # Each burst beat can change DQ, so hold must check the next launch.
    if {$doubled && $inverted} {
        set read_capture [get_keepers -nowarn {
            core|u_frame|u_board|u_sdram|u_sdram|dout[*]
            core|u_frame|u_board|u_sdram|u_sdram|dout[*]~DUPLICATE*
        }]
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
