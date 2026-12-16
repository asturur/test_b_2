// Main's file-I/O commands drive the selected HPS and JTFRAME download modules.
`timescale 1ns/1ps
module rom_transfer_tb;
    reg clk=0, rst=1, selected=0, uio=0, strobe=0;
    reg [15:0] word_in=0;
    always #5 clk=!clk;
    tri [45:0] bus;
    assign bus[35:33] = {selected && !uio,selected && uio,strobe};
    tri [35:0] ext;
    assign ext[32]=0;
    assign bus[31:16] = word_in;
    wire active, uploading, wr, wait_io;
    wire [15:0] index;
    wire [7:0] data;
    wire [26:0] addr;
    hps_io #(.CONF_STR(""),.CONF_STR_BRAM(1),.STRLEN(1024)) host(.clk_sys(clk),.HPS_BUS(bus),.EXT_BUS(ext),
        .ioctl_download(active),.ioctl_upload(uploading),.ioctl_index(index),
        .ioctl_wr(wr),.ioctl_addr(addr),.ioctl_dout(data),.ioctl_wait(wait_io));
    wire rom, game_wr, read_ddr;
    wire [26:0] game_addr;
    wire [7:0] game_data, burst, volume;
    wire [17:0] mod;
    wire [31:0] dips;
    wire [28:0] address_ddr;
    reg valid=0;
    reg [63:0] read_data=0;
    jtframe_de25_dwnld download(.clk(clk),.rst(rst),.dwnld_busy(1'b0),.prog_we(1'b0),.prog_rdy(1'b1),
        .hps_download(active),.hps_upload(uploading),.hps_index(index[7:0]),.hps_wr(wr),
        .hps_addr(addr),.hps_dout(data),.hps_wait(wait_io),.ioctl_rom(rom),.ioctl_wr(game_wr),
        .ioctl_addr(game_addr),.ioctl_dout(game_data),.core_mod(mod),.game_vol(volume),.dipsw(dips),
        .ddram_busy(1'b0),.ddram_burstcnt(burst),.ddram_addr(address_ddr),
        .ddram_dout(read_data),.ddram_dout_ready(valid),.ddram_rd(read_ddr));
    function [7:0] pattern(input integer n);
        pattern=8'h3d+n*13;
    endfunction
    integer observed=0;
    always @(negedge clk) if (rom && game_wr) begin
        if (game_addr !== observed || game_data !== pattern(observed))
            $fatal(1,"ROM byte %d: address %h, data %h",observed,game_addr,game_data);
        observed=observed+1;
    end
    task send(input [15:0] value);
        @(negedge clk); word_in=value; strobe=1; selected=1;
        @(negedge clk); strobe=0;
        repeat(3) @(negedge clk);
    endtask
    task deselect;
        selected=0; repeat(4) @(negedge clk);
    endtask
    task start_file(input [7:0] idx,input [15:0] offset);
        send('h55); send(idx); deselect();
        send('h53); send(1); send(offset); send(0); deselect();
    endtask
    task end_file;
        send('h53); send(0); deselect();
    endtask
    reg [7:0] expected[0:1023];
    initial begin
        $readmemh("cfgstr.hex",expected);
        repeat(5) @(negedge clk);
        rst=0;
        uio=1;
        send('h14);
        for(integer i=0;i<1024;i++) begin
            send(0);
            if(bus[7:0]!==expected[i] || $isunknown(bus[7:0])) $fatal(1,"OSD readback at %0d",i);
        end
        deselect(); uio=0;
        start_file(1,0); send('h54); send('h62); send('h78); send(2); deselect(); end_file();
        if(mod!==18'h20062 || volume!=='h78) $fatal(1,"MRA mod/volume");
        start_file(254,0); send('h54);
        for(integer i=0;i<4;i++) send('h70+i);
        deselect(); end_file();
        if(dips!==32'h73727170) $fatal(1,"MRA DIP switches");
        start_file(0,0); send('h54);
        for(integer i=0;i<13;i++) send(pattern(i));
        deselect(); end_file();
        if(observed!=13 || rom || wait_io || addr!=13) $fatal(1,"direct ROM transfer length");
        observed=0;
        start_file(0,13); end_file();
        if(addr!=13 || !wait_io) $fatal(1,"DDR ROM length/handshake");
        wait(!wait_io); repeat(4) @(negedge clk);
        if(observed!=13) $fatal(1,"DDR ROM transfer length %0d",observed);
        $display("PASS 1024-byte OSD readback, MRA mod/volume/DIP writes and exact direct/DDR ROM byte streams");
        $finish;
    end
    initial begin
        @(posedge read_ddr);
        if(burst!==128 || address_ddr!==29'h6000000) $fatal(1,"DDR burst address");
        repeat(3) @(negedge clk);
        for(integer j=0;j<128;j++) begin
            for(integer b=0;b<8;b++) read_data[8*b+:8]=pattern(j*8+b);
            valid=1; @(negedge clk);
        end
        valid=0;
    end
    initial #300000 $fatal(1,"timeout");
endmodule
