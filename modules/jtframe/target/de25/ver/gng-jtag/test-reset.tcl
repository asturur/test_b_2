# SPDX-License-Identifier: GPL-3.0-or-later
set sof /work/jtgng_FPGA_FIRST.sof
set rom /work/gng.rom
if {[file size $rom] != 360448} {error "Unexpected ROM payload size"}
for {set i 0} {$i < 100} {incr i} {
    refresh_connections
    set devices [get_service_paths device]
    if {[llength $devices] == 1} {break}
    after 50
}
if {[llength $devices] != 1} {error "Expected one FPGA"}
set design [design_load $sof]
set instance [design_instantiate $design]
design_link $instance [lindex $devices 0]
refresh_connections
set paths [get_service_paths master]
set gp_paths [lsearch -all -inline -glob $paths "*fpga_m*"]
set ram_paths [lsearch -all -inline -glob $paths "*hps_f2sdram*"]
if {[llength $gp_paths] != 1 || [llength $ram_paths] != 1} {error "Required JTAG masters are missing: $paths"}
set gp [claim_service packet [file dirname [lindex $gp_paths 0]] jtgng_bulk_loader]
set ram [claim_service master [lindex $ram_paths 0] jtgng_staging]
set ack_checks 0
proc packet_write {gp words} {
    set count [expr {4*[llength $words]}]
    if {$count>65535} {error "Packet too large"}
    set data [list 0 0 [expr {$count>>8}] [expr {$count&255}] 0 2 0 0]
    foreach value $words {
        lappend data [expr {$value&255}] [expr {($value>>8)&255}] [expr {($value>>16)&255}] [expr {($value>>24)&255}]
    }
    set reply [packet_send_command $gp $data]
    set reply [lmap b $reply {expr {$b&255}}]
    if {$reply ne [list 128 0 [expr {$count>>8}] [expr {$count&255}]]} {error "Bad packet response: $reply for $count bytes"}
}
proc reg_read {gp address} {
    set data [list 20 0 0 4 [expr {($address>>24)&255}] [expr {($address>>16)&255}] [expr {($address>>8)&255}] [expr {$address&255}]]
    set bytes [packet_send_command $gp $data]
    if {[llength $bytes]!=4} {error "Register read failed: $bytes"}
    return [expr {[lindex $bytes 0] | ([lindex $bytes 1]<<8) | ([lindex $bytes 2]<<16) | ([lindex $bytes 3]<<24)}]
}
proc gp_write {gp value} {packet_write $gp [list $value]}
proc data_wave {select value} {
    set low [expr {0x80000000 | $select | ($value&65535)}]
    set high [expr {$low|0x20000}]
    return [concat [lrepeat 16 $low] [lrepeat 16 $high] [lrepeat 16 $low]]
}
proc wait_ack {gp expected} {
    global ack_checks
    set deadline [expr {[clock milliseconds]+10000}]
    while {[clock milliseconds] < $deadline} {
        set value [reg_read $gp 0x20010]
        if {(($value>>17)&1)==$expected} {incr ack_checks; return $value}
        after 1
    }
    error [format "ACK timeout: expected %d, GPI=%08X" $expected $value]
}
proc transfer {gp select value} {
    set low [expr {0x80000000 | $select | ($value & 65535)}]
    gp_write $gp $low
    gp_write $gp [expr {$low | 0x20000}]
    set response [wait_ack $gp 1]
    gp_write $gp $low
    wait_ack $gp 0
    return [expr {$response & 65535}]
}
proc command {gp select cmd values} {
    gp_write $gp 0x80000000
    wait_ack $gp 0
    transfer $gp $select $cmd
    set result {}
    foreach value $values {lappend result [transfer $gp $select $value]}
    gp_write $gp 0x80000000
    wait_ack $gp 0
    return $result
}
proc file_bytes {gp index path} {
    set f [open $path rb]; set data [read $f]; close $f
    binary scan $data cu* values
    command $gp 0x40000 0x55 [list $index]
    command $gp 0x40000 0x53 {255}
    command $gp 0x40000 0x54 $values
    command $gp 0x40000 0x53 {0}
    puts "FILE_INDEX=$index BYTES=[string length $data] DONE"
    flush stdout
}
proc video_read {gp label} {
    set video [command $gp 0x100000 0x23 [lrepeat 18 0]]
    set width [expr {[lindex $video 1] | ([lindex $video 2]<<16)}]
    set height [expr {[lindex $video 3] | ([lindex $video 4]<<16)}]
    set frame [expr {[lindex $video 7] | ([lindex $video 8]<<16)}]
    puts "$label VIDEO_WIDTH=$width VIDEO_HEIGHT=$height FRAME_TICKS=$frame WORDS=$video"
    flush stdout
    return [list $width $height $frame]
}
proc joystick {gp value duration} {
    # Keep JTAG diagnostic transactions outside the active button interval.
    # Long coin pulses clear credits in this ROM, so bound the whole transaction.
    set start [clock milliseconds]
    command $gp 0x100000 0x02 [list $value 0]
    after $duration
    command $gp 0x100000 0x02 {0 0}
    set elapsed [expr {[clock milliseconds]-$start}]
    puts "JOY_PULSE VALUE=$value REQUEST_MS=$duration TRANSACTION_MS=$elapsed"; flush stdout
    set state [host_read $gp JOY_RELEASE]
    if {[lindex $state 0]!=0} {error "Joystick did not release"}
    if {$value==128 && $elapsed>=200} {error "Coin pulse exceeded the 200 ms transaction limit"}
}
proc capture {ram label} {
    set bases {0xb0000000}
    if {[string match "*-playing" $label]} {set bases {0xb0000000 0xb0200000 0xb0400000}}
    foreach base $bases {
        set path /work/$label-$base.bin
        master_read_to_file $ram $path $base 256
        set f [open $path rb]; binary scan [read $f] cu* h; close $f
        set width [expr {([lindex $h 6]<<8)|[lindex $h 7]}]
        set height [expr {([lindex $h 8]<<8)|[lindex $h 9]}]
        set stride [expr {([lindex $h 10]<<8)|[lindex $h 11]}]
        set header [expr {([lindex $h 2]<<8)|[lindex $h 3]}]
        set size [expr {$header+$stride*$height}]
        puts "CAPTURE $label BASE=$base TYPE=[lindex $h 0] FORMAT=[lindex $h 1] WIDTH=$width HEIGHT=$height STRIDE=$stride SIZE=$size"
        flush stdout
        if {[lindex $h 0]==1 && $header==256 && $width>0 && $width<=1024 && $height>0 && $height<=1024 && $size<=2097152} {
            master_read_to_file $ram $path $base $size
        }
    }
}
proc host_read {gp label} {
    set state [command $gp 0x100000 0x7e {0 0 0 0}]
    puts "$label HOST_STATE=$state"; flush stdout
    return $state
}
set outcome [catch {
    gp_write $gp 0x80000000
    command $gp 0x100000 0x02 {0 0}
    for {set cycle 1} {$cycle<=3} {incr cycle} {
        command $gp 0x100000 0x1e {1 0 0 0 0 0 0 0}
        set state [host_read $gp RESET_ASSERT]
        if {[lindex $state 2]!=1} {error "Reset was not asserted"}
        after 500
        command $gp 0x100000 0x1e {0 0 0 0 0 0 0 0}
        set state [host_read $gp RESET_RELEASE]
        if {[lindex $state 2]!=0} {error "Reset was not released"}
        puts "RESET_CYCLE=$cycle WAITING_FOR_GAME_READY"; flush stdout
        # Let the startup sequence complete before testing inputs.
        after 30000
        set video [video_read $gp RESET_$cycle]
        if {[lrange $video 0 1] ne {256 224}} {error "Incorrect reported resolution: $video"}
        capture $ram reset${cycle}-ready
        joystick $gp 0x80 50
        after 500
        capture $ram reset${cycle}-credit
        joystick $gp 0x40 300
        after 15000
        joystick $gp 0x100 200
        capture $ram reset${cycle}-playing
        joystick $gp 0x100 200
        puts "RESET_CYCLE=$cycle COMPLETE"; flush stdout
    }
    # Finish with an isolated right/fire input from a credited game.
    joystick $gp 0x11 700
    joystick $gp 0x100 200
    capture $ram controls-after
    joystick $gp 0x100 200
    video_read $gp FINAL
} message options]
catch {command $gp 0x100000 0x02 {0 0}}
catch {command $gp 0x100000 0x1e {0 0 0 0 0 0 0 0}}
catch {gp_write $gp 0}
puts "FINAL_GPO=[format %08X [reg_read $gp 0x20000]] CORE_ID=[format %08X [reg_read $gp 0x20010]]"
close_service master $ram
close_service packet $gp
if {$outcome} {return -options $options $message}
exit 0
