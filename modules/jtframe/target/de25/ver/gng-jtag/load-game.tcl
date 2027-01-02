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
set outcome [catch {
    set initial [reg_read $gp 0x20000]
    if {$initial!=0 && $initial!=0x40000000} {error "Unexpected GPO before load"}
    if {[reg_read $gp 0x20010]!=0x5ca623a4} {error "Unexpected core identity"}
    puts "JTGNG_IDENTITY_OK PACKET_MASTER_READY"
    gp_write $gp 0x80000000
    after 100
    # End any stale transfer before starting a fresh ROM download.
    command $gp 0x40000 0x53 {0}
    command $gp 0x100000 0x01 {0}
    command $gp 0x100000 0x1e {0 0 0 0 0 0 0 0}
    file_bytes $gp 1 /work/gng.mod
    file_bytes $gp 254 /work/gng.dip
    # Exercise the padded waveform against the known configuration string.
    set expected ""
    for {set round 1} {$round<=3} {incr round} {
        gp_write $gp 0x80000000
        transfer $gp 0x100000 0x14
        set config ""
        for {set i 0} {$i<1024} {incr i} {
            packet_write $gp [data_wave 0x100000 0]
            set value [wait_ack $gp 0]
            set byte [expr {$value&255}]
            if {$byte==0} {break}
            append config [format %c $byte]
        }
        gp_write $gp 0x80000000
        if {$i==1024 || ![string match "JTGNG;;DIP;*;V,*" $config]} {
            error "Unexpected or unterminated GNG configuration: $config"
        }
        if {$round==1} {set expected $config}
        if {$config ne $expected} {error "Padded waveform config mismatch: $config"}
        puts "PADDED_WAVEFORM_CONFIG_ROUND_$round=PASS"
    }
    command $gp 0x40000 0x55 {0}
    command $gp 0x40000 0x53 {255}
    gp_write $gp 0x80000000
    transfer $gp 0x40000 0x54
    set f [open $rom rb]
    set offset 0
    set start [clock milliseconds]
    while {![eof $f]} {
        set data [read $f 128]
        if {[string length $data]==0} {break}
        binary scan $data cu* values
        set words {}
        foreach byte $values {lappend words {*}[data_wave 0x40000 $byte]}
        packet_write $gp $words
        wait_ack $gp 0
        incr offset [string length $data]
        if {$offset%16384==0} {
            puts "ROM_BYTES_SENT=$offset/360448 ELAPSED_MS=[expr {[clock milliseconds]-$start}]"
            flush stdout
        }
    }
    close $f
    gp_write $gp 0x80000000
    command $gp 0x40000 0x53 {0}
    puts "ROM_TRANSFER_COMPLETE BYTES=$offset ACK_CHECKS=$ack_checks"
    flush stdout
    after 1500
    for {set i 1} {$i<=3} {incr i} {video_read $gp "SAMPLE_$i"; after 1000}
    foreach base {0xb0000000 0xb0200000 0xb0400000} {
        master_read_to_file $ram /work/header-$base.bin $base 256
    }
    puts "FRAME_HEADERS_SAVED"
} message options]
if {$outcome} {
    catch {gp_write $gp 0x40000000}
    puts "TEST_FAILED: $message"
} else {
    gp_write $gp 0
    puts "GPO_RESTORED=0 CORE_ID=[format %08X [reg_read $gp 0x20010]]"
}
close_service master $ram
close_service packet $gp
if {$outcome} {return -options $options $message}
flush stdout
exit 0
