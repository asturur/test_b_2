# Quartus invokes this project hook before Platform Designer IP generation.
set script_dir [file dirname [file normalize [info script]]]
source [file join $script_dir hps_inputs.tcl]
if {$de25_platform_inputs eq ""} {
    return
}
lassign $quartus(args) _ project revision
set project [file normalize $project]
cd [file dirname $project]

set bootloader [file join $de25_platform_inputs u-boot-spl-dtb.hex]
if {![file isfile $bootloader] || [file size $bootloader] == 0} {
    error "Missing DE25 bootloader: $bootloader"
}

file mkdir ip/terasic-ghrd
exec cp -a $de25_ghrd/. ip/terasic-ghrd/ >@stdout 2>@stderr
cd ip
exec qsys-generate --upgrade-ip-cores \
    terasic-ghrd/peripheral_subsys/ip/peripheral_subsys/sysid.ip >@stdout 2>@stderr
exec qsys-script --quartus-project=$project --rev=$revision \
    --script=[file join $script_dir create_mister_hps.tcl] >@stdout 2>@stderr
