# Generated PLL constraints can create the board reference before this shared
# file is read.  Reuse a clock already attached to each port, otherwise create
# the platform clock here.  This avoids both duplicate-clock warnings and
# name-dependent clock groups in every core build.
set de25_board_ref_clock \
    [get_clocks -nowarn -of_objects [get_ports CLOCK0_50]]
if {[get_collection_size $de25_board_ref_clock] == 0} {
    create_clock -name CLOCK0_50 -period 20.000 [get_ports CLOCK0_50]
    set de25_board_ref_clock \
        [get_clocks -nowarn -of_objects [get_ports CLOCK0_50]]
}
# Use the same build-time clock declaration as the startup programmer.
set de25_clock1_period 20.000
foreach_in_collection assignment [get_all_global_assignments -name VERILOG_MACRO] {
    if {[regexp {^DE25_GAME_REF_HZ=([0-9]+)$} [lindex $assignment 2] -> hz]} {
        set de25_clock1_period [expr {1.0e9 / $hz}]
    }
}
set de25_board_aux_clocks {}
foreach de25_aux_port_name {CLOCK1_50 CLOCK2_50} {
    set de25_aux_port [get_ports -nowarn $de25_aux_port_name]
    if {[get_collection_size $de25_aux_port] == 1} {
        set de25_aux_clock [get_clocks -nowarn -of_objects $de25_aux_port]
        if {[get_collection_size $de25_aux_clock] == 0} {
            set period [expr {$de25_aux_port_name eq "CLOCK1_50" ? $de25_clock1_period : 20.000}]
            create_clock -name $de25_aux_port_name -period $period $de25_aux_port
            set de25_aux_clock \
                [get_clocks -nowarn -of_objects $de25_aux_port]
        }
        lappend de25_board_aux_clocks $de25_aux_clock
    }
}
set de25_hps_ref_clock \
    [get_clocks -nowarn -of_objects [get_ports HPS_CLK_25]]
if {[get_collection_size $de25_hps_ref_clock] == 0} {
    create_clock -name HPS_CLK_25 -period 40.000 [get_ports HPS_CLK_25]
}

# Platform Designer inserts JTAG Avalon masters into the HPS subsystem. TCK is
# unrelated to every functional clock and the generated bridges contain their
# own clock-crossing synchronizers. Create the debug clock before assembling
# the asynchronous groups so recovery/removal analysis does not invent a
# phase relationship between TCK and the platform or core PLLs.
set de25_jtag_tck [get_ports -nowarn altera_reserved_tck]
if {[get_collection_size $de25_jtag_tck] == 1 &&
    [get_collection_size \
        [get_clocks -nowarn -of_objects $de25_jtag_tck]] == 0} {
    create_clock -name altera_reserved_tck -period 30.000 $de25_jtag_tck
}
set de25_jtag_clock \
    [get_clocks -nowarn -of_objects $de25_jtag_tck]

# Quartus reads project SDC before automatically discovered IP constraints.
# Source the two generated IOPLL constraints so their clock objects exist when
# the asynchronous groups below are evaluated.
foreach_in_collection assignment [get_all_global_assignments -name QIP_FILE] {
    set qip [lindex $assignment 2]
    if {[file tail $qip] eq "pll.qip"} {
        source [file join [file dirname $qip] pll.sdc]
    }
}

# JTFRAME uses a separate game PLL. Create its forwarded SDRAM clock before
# clock groups are assembled, keeping every game output and the SDRAM pin
# clock in one related domain, separate from the platform infrastructure PLL.
set de25_jt_clocks [get_clocks -nowarn {
    core|game_clocks_outclk*
}]
if {[get_collection_size $de25_jt_clocks] > 0} {
    set de25_sdram_sdc ""
    foreach_in_collection assignment [get_all_global_assignments -name SDC_FILE] {
        set sdc [lindex $assignment 2]
        if {[file tail $sdc] eq "sdram_clk.sdc"} {
            set de25_sdram_sdc $sdc
            break
        }
    }
    if {$de25_sdram_sdc eq ""} { error "Missing DE25 sdram_clk.sdc assignment" }
    source $de25_sdram_sdc
    set de25_jt_clocks [add_to_collection $de25_jt_clocks \
        [get_clocks DE25_JT_SDRAM]]
}

# Each HDMI route has its own launch domain and forwarded (inverted) clock.
# SDRAM96 selects game output 3 for clk_sys and therefore for native HDMI.
set native_index 0
set hdmi_delay_ns 0.0
foreach_in_collection assignment [get_all_global_assignments -name VERILOG_MACRO] {
    set macro [lindex $assignment 2]
    if {[string match "JTFRAME_SDRAM96=*" $macro]} { set native_index 3 }
    if {[regexp {^DE25_HDMI_CLOCK_DELAY_TAP=([0-7])$} $macro -> tap]} {
        # ADV7513 register 0xBA, bits 7:5. Tap 3 is zero, in 400 ps steps.
        set hdmi_delay_ns [expr {($tap - 3) * 0.4}]
    }
}
set platform_root {platform_clocks|infrastructure_pll_outclk}
set native_master [get_clocks "core|game_clocks_outclk$native_index"]
set scaled_master [get_clocks "${platform_root}2"]
set hdmi_pin [get_ports HDMI_TX_CLK]
set hdmi_bus [get_ports {HDMI_TX_D[*] HDMI_TX_DE HDMI_TX_HS HDMI_TX_VS}]
foreach {name master} [list DE25_HDMI_NATIVE $native_master DE25_HDMI_SCALED $scaled_master] {
    create_generated_clock -name $name -master_clock $master -source [get_clock_info -targets $master] \
        -invert -add $hdmi_pin
    set_output_delay -clock $name -reference_pin $hdmi_pin -add_delay -max [expr {1.800 - $hdmi_delay_ns}] $hdmi_bus
    set_output_delay -clock $name -reference_pin $hdmi_pin -add_delay -min [expr {-1.300 - $hdmi_delay_ns}] $hdmi_bus
}
set_false_path -to $hdmi_pin
set de25_jt_clocks [add_to_collection $de25_jt_clocks [get_clocks DE25_HDMI_NATIVE]]
set scaled_domain [add_to_collection $scaled_master [get_clocks DE25_HDMI_SCALED]]
set groups [list set_clock_groups -asynchronous -group $de25_jt_clocks -group $scaled_domain \
    -group [get_clocks "${platform_root}0"] -group [get_clocks "${platform_root}1"] \
    -group $de25_board_ref_clock]
foreach clock [concat $de25_board_aux_clocks [list $de25_jtag_clock]] {
    if {[get_collection_size $clock]} { lappend groups -group $clock }
}
{*}$groups

# Platform V2 samples each asynchronous core channel through an explicit
# meta/sync pair. Only the first stage accepts an unrelated core clock.
set de25_audio_sample_meta [get_keepers -nowarn {
    *audio|left_meta[*]
    *audio|right_meta[*]
}]
if {[get_collection_size $de25_audio_sample_meta] > 0} {
    set_false_path -to $de25_audio_sample_meta
}
# reset_request is generated in the core system domain. audio_reset_pipe is
# its assertion/release synchronizer in the unrelated fixed I2S domain, so
# only the first stage is an asynchronous timing endpoint.
set de25_audio_reset_meta [get_keepers -nowarn {audio_reset_pipe[0]}]
if {[get_collection_size $de25_audio_reset_meta] > 0} {
    set_false_path -to $de25_audio_reset_meta
}

# MiSTer's OSD calculates its horizontal placement from slowly changing
# configuration registers written in clk_sys. The video domain samples the
# result only at an active-video edge, so this is a functional CDC rather than
# a same-cycle transfer. Preserve the upstream MiSTer exception on both sides
# of the sampled placement register.
set de25_osd_slow_pipeline [get_keepers -nowarn {
    *shell_osd|v_cnt*
    *shell_osd|v_osd_start*
    *shell_osd|v_info_start*
    *shell_osd|h_osd_start*
    *shell_osd|half*
}]
if {[get_collection_size $de25_osd_slow_pipeline] > 0} {
    set_false_path -to $de25_osd_slow_pipeline
}
set de25_osd_slow_sources [get_keepers -nowarn {
    *shell_osd|v_osd_start*
    *shell_osd|v_info_start*
    *shell_osd|h_osd_start*
    *shell_osd|rot*
    *shell_osd|dsp_width*
}]
if {[get_collection_size $de25_osd_slow_sources] > 0} {
    set_false_path -from $de25_osd_slow_sources
}
set de25_osd_vcount [get_keepers -nowarn {*shell_osd|osd_vcnt*}]
if {[get_collection_size $de25_osd_vcount] > 0} {
    set_multicycle_path -setup 2 -to $de25_osd_vcount
    set_multicycle_path -hold 1 -to $de25_osd_vcount
}

# Constrain the fastest selectable I2S BCLK (96 kHz stereo, MCLK / 8).
# The default 48 kHz mode doubles every bit interval. Serial data and
# LRCLK change on BCLK falling edges and the ADV7513 samples them on rising
# edges. Model the forwarded clock and the receiver's 2 ns setup/hold limits.
set de25_hdmi_audio_master \
    [get_clocks -nowarn -of_objects [get_ports -nowarn HDMI_MCLK]]
set de25_hdmi_audio_clock_port [get_ports -nowarn HDMI_SCLK]
set de25_hdmi_audio_clock_register \
    [get_keepers -nowarn {*audio|bit_clock}]
if {[get_collection_size $de25_hdmi_audio_master] == 1 &&
    [get_collection_size $de25_hdmi_audio_clock_port] == 1 &&
    [get_collection_size $de25_hdmi_audio_clock_register] == 1} {
    create_generated_clock -name DE25_HDMI_SCLK \
        -master_clock $de25_hdmi_audio_master \
        -source [get_clock_info -targets $de25_hdmi_audio_master] \
        -divide_by 8 $de25_hdmi_audio_clock_register
    set de25_hdmi_audio_outputs [get_ports -nowarn {
        HDMI_I2S HDMI_LRCLK
    }]
    set_output_delay -clock [get_clocks DE25_HDMI_SCLK] \
        -reference_pin $de25_hdmi_audio_clock_port \
        -max 2.000 $de25_hdmi_audio_outputs
    set_output_delay -clock [get_clocks DE25_HDMI_SCLK] \
        -reference_pin $de25_hdmi_audio_clock_port \
        -min -2.000 $de25_hdmi_audio_outputs

    # word_clock and serial_data use a synchronous MCLK clock enable which is
    # active only on BCLK falling edges. TimeQuest otherwise assumes these
    # registers may launch on the MCLK edge immediately before BCLK rises.
    # The four-cycle start multicycle models the enforced half-BCLK interval.
    set de25_hdmi_audio_data_registers [get_keepers -nowarn {
        *audio|word_clock *audio|serial_data
    }]
    # Silent personas can optimize serial_data to a constant while LRCLK
    # remains live. Apply the edge relationship to every surviving register.
    if {[get_collection_size $de25_hdmi_audio_data_registers] > 0} {
        set_multicycle_path -setup -start 4 \
            -from $de25_hdmi_audio_data_registers \
            -to $de25_hdmi_audio_outputs
        set_multicycle_path -hold -start 4 \
            -from $de25_hdmi_audio_data_registers \
            -to $de25_hdmi_audio_outputs
    }
}
# MCLK and BCLK are forwarded clocks, not receiver-sampled data outputs.
set_false_path -to [get_ports -nowarn {HDMI_MCLK HDMI_SCLK}]

# ADV7513 I2C is an asynchronous open-drain management bus. Its protocol
# frequency and edge spacing are generated by the 50 MHz initializer FSM.
set_false_path -from [get_ports -nowarn {HDMI_I2C_SCL HDMI_I2C_SDA}]
set_false_path -to [get_ports -nowarn {HDMI_I2C_SCL HDMI_I2C_SDA}]

# JTAG serial control/data pins are asynchronous protocol signals.
set_false_path -from [get_ports -nowarn {
    altera_reserved_tdi altera_reserved_tms
}]
set_false_path -to [get_ports -nowarn altera_reserved_tdo]

# HPS reset-manager outputs are asynchronous reset sources. Platform Designer
# reset controllers and the shell's reset pipes synchronize their release.
set_false_path -from [get_keepers {*sundancemesa_hps_inst~intosc_clk.reg}]

# PLL lock-loss and platform-reset logic asynchronously disables CKE, both
# chip selects, and DQ drive as an emergency safety action. These paths are
# intentionally not timed as normal source-synchronous SDRAM transactions.
set de25_pll_control_registers [get_keepers -nowarn {
    *|tennm_ph2_iopll~pll_ctrl_reg
}]
if {[get_collection_size $de25_pll_control_registers] > 0} {
    set_false_path -from $de25_pll_control_registers -to [get_ports {
        DRAM_CKE DRAM_CS_n[*] DRAM_DQ[*]
    }]
}

# The reset pipes assert through their asynchronous clear inputs, then release
# only through three clocked stages. Recovery/removal analysis on the clear pins
# does not describe the synchronized release seen by downstream logic.
set_false_path -to [get_pins -nowarn -hierarchical {
    *reset_pipe*clrn
    *init_sync*clrn
}]
set de25_reset_request_clr [get_pins -nowarn {reset_request|clrn}]
if {[get_collection_size $de25_reset_request_clr] > 0} {
    set_false_path -to $de25_reset_request_clr
}

set_false_path -from [get_ports {KEY[*]}]
set_false_path -from [get_ports {SW[*]}]
set uart_rx [get_ports -nowarn FPGA_UART_RX]
if {[get_collection_size $uart_rx]} { set_false_path -from $uart_rx }
set_false_path -from [get_ports HPS_ENET_RX_CTL]
set_false_path -from [get_ports HPS_USB_DIR]
set_false_path -from [get_ports HPS_USB_NXT]
set_false_path -from [get_ports HDMI_TX_INT]
set_false_path -to [get_ports {LED[*]}]
set_false_path -to [get_ports FPGA_UART_TX]

derive_clock_uncertainty
