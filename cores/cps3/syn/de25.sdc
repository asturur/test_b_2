# VS clocks the MMR status latch. Model every master rising edge as a
# possible VS edge to cover that transfer within TimeQuest's period limit.
set cps3_vs_source [get_pins -nowarn {core|game_clocks|tennm_ph2_iopll|out_clk[3]}]
set cps3_vs [get_registers -nowarn {core|u_game|u_game|u_video|u_timing|VS}]
if {[get_collection_size $cps3_vs_source] && [get_collection_size $cps3_vs]} {
    create_generated_clock -name DE25_CPS3_VSYNC -source $cps3_vs_source -divide_by 1 $cps3_vs
}
