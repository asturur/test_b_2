-- Exercise the selected VHDL scaler with independent clocks and an Avalon
-- burst memory model. Native 64x32 red video must survive capture and scanout
-- in a centered window on a 640x480 HDMI raster.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;

entity scaled_video_tb is end;
architecture tb of scaled_video_tb is
    signal ic, oc, mc, rst_n : std_logic := '0';
    signal hs, vs, de, o_de, o_vs, o_hs : std_logic;
    signal r, g, b : unsigned(7 downto 0);
    signal x : natural range 0 to 79 := 0;
    signal y : natural range 0 to 39 := 0;
    signal rd, wr, rv : std_logic := '0';
    signal addr : std_logic_vector(27 downto 0);
    signal bc : std_logic_vector(7 downto 0);
    signal wd, data : std_logic_vector(127 downto 0);
    signal reads, writes : natural := 0;
begin
    ic <= not ic after 32 ns;
    oc <= not oc after 20 ns;
    mc <= not mc after 5 ns;
    rst_n <= '1' after 1 us;
    process(ic) begin
        if rising_edge(ic) then
            if x = 79 then x <= 0; y <= (y+1) mod 40;
            else x <= x+1; end if;
        end if;
    end process;
    de <= '1' when x < 64 and y < 32 else '0';
    hs <= '1' when x >= 67 and x < 74 else '0';
    vs <= '1' when y >= 34 and y < 37 else '0';
    dut: entity work.ascal generic map (
        rambase => x"30000000", ramsize => x"00200000",
        palette => false, palette2 => false, adaptive => false, frac => 8,
        ohres => 1024, ihres => 1024, n_dw => 128, n_aw => 28, n_burst => 256
    ) port map (
        i_r => x"F0", i_g => x"20", i_b => x"10", i_hs => hs, i_vs => vs,
        i_fl => '0', i_de => de, i_ce => '1', i_clk => ic,
        o_clk => oc, o_ce => '1', o_r => r, o_g => g, o_b => b,
        o_de => o_de, o_vs => o_vs, o_hs => o_hs, mode => "01000",
        htotal => 800, hsstart => 656, hsend => 752, hdisp => 640,
        hmin => 20, hmax => 619, vtotal => 525, vsstart => 490,
        vsend => 492, vdisp => 480, vmin => 0, vmax => 479,
        poly_clk => ic, poly_a => (others => '0'), poly_dw => (others => '0'),
        poly_wr => '0', avl_clk => mc, avl_waitrequest => '0', avl_read => rd,
        avl_write => wr, avl_readdata => data, avl_readdatavalid => rv,
        avl_address => addr, avl_burstcount => bc, avl_writedata => wd, reset_na => rst_n
    );
    process(mc)
        type storage is array(0 to 3*1024-1) of std_logic_vector(127 downto 0);
        variable mem : storage := (others => (others => '0'));
        variable ra, wa, remain, left_write : natural := 0;
        -- Only the first 16 KiB of each 2 MiB frame store is touched.
        function slot(a : std_logic_vector) return natural is
        begin
            return to_integer(unsigned(a(18 downto 17))) * 1024 + to_integer(unsigned(a(9 downto 0)));
        end;
    begin
        if rising_edge(mc) then
            rv <= '0';
            if remain > 0 then
                data <= mem(ra); rv <= '1'; ra := ra+1; remain := remain-1;
            end if;
            if rd='1' then
                assert remain=0 report "overlapping model reads" severity failure;
                ra := slot(addr); remain := to_integer(unsigned(bc)); reads <= reads+1;
            end if;
            if wr='1' then
                if left_write=0 then wa := slot(addr); left_write := to_integer(unsigned(bc)); end if;
                mem(wa) := wd; wa := wa+1; left_write := left_write-1; writes <= writes+1;
            end if;
        end if;
    end process;
    process begin
        wait for 90 ms;
        assert false report "640x480 scanout timed out" severity failure;
    end process;
    process
        variable active, red, black, syncs : natural := 0;
    begin
        for i in 1 to 3 loop wait until rising_edge(o_vs); end loop;
        for i in 1 to 800*525 loop
            wait until rising_edge(oc);
            if o_de='1' then
                active := active+1;
                if r=x"F0" and g=x"20" and b=x"10" then red := red+1; end if;
                if r=0 and g=0 and b=0 then black := black+1; end if;
            end if;
            if o_hs='1' then syncs := syncs+1; end if;
        end loop;
        report "active=" & integer'image(active) & " native=" & integer'image(red) & " border=" & integer'image(black);
        assert active=640*480 and syncs=96*525 severity failure;
        assert reads>0 and writes>0 and red>280000 and black>=18000 severity failure;
        report "PASS native framebuffer capture and scaled 640x480 scanout";
        finish;
    end process;
end;
