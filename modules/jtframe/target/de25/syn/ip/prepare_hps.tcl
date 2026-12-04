# Quartus invokes this project hook before Platform Designer IP generation.
set script_dir [file dirname [file normalize [info script]]]
source [file join $script_dir hps_inputs.tcl]
if {$de25_platform_inputs eq ""} {
    return
}
lassign $quartus(args) _ project revision
set project [file normalize $project]
cd [file dirname $project]

foreach name {u-boot-spl-dtb.hex menu_v2.rbf.hps-io-hash} {
    set input [file join $de25_platform_inputs $name]
    if {![file isfile $input] || [file size $input] == 0} {
        error "Missing DE25 build input: $input"
    }
}

file mkdir ip/terasic-ghrd
exec cp -a $de25_ghrd/. ip/terasic-ghrd/ >@stdout 2>@stderr
cd ip
exec qsys-generate --upgrade-ip-cores \
    terasic-ghrd/peripheral_subsys/ip/peripheral_subsys/sysid.ip >@stdout 2>@stderr
exec qsys-script --quartus-project=$project --rev=$revision \
    --script=[file join $script_dir create_mister_hps.tcl] >@stdout 2>@stderr
