set de25_platform_inputs ""
set de25_ghrd ""
if {[info exists ::env(DE25_PLATFORM_INPUTS)] && $::env(DE25_PLATFORM_INPUTS) ne ""} {
    set de25_root [pwd]
    if {[info exists ::env(JTROOT)] && $::env(JTROOT) ne ""} {
        set de25_root $::env(JTROOT)
    }
    set de25_platform_inputs [file normalize [file join $de25_root $::env(DE25_PLATFORM_INPUTS)]]
    set de25_ghrd [file join $de25_platform_inputs terasic-ghrd]
    if {[info exists ::env(DE25_GHRD)] && $::env(DE25_GHRD) ne ""} {
        set de25_ghrd [file normalize [file join $de25_root $::env(DE25_GHRD)]]
    }
}
