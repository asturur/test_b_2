// standard game interface for JTFRAME based
// games. The different configurations are
// enabled via macros defined in cfg/macros.def
    input           wire rst,
    input           wire clk,        // always matched to the SDRAM clock
    input           wire rst24, clk24,
`ifdef JTFRAME_CLK48
    input           wire rst48, clk48,
`endif
    input           wire rst96, clk96,
`ifdef JTFRAME_PXLCLK
    input           wire pxl2_cen, pxl_cen,
`else
    output          wire pxl2_cen, pxl_cen,
`endif
    output   wire [`JTFRAME_COLORW-1:0]  red, green, blue,
    output          wire LHBL, LVBL, HS, VS,
    // cabinet I/O
    input   wire [ 3:0]  cab_1p, coin,
    input   wire [`JTFRAME_BUTTONS+3:0] joystick1, joystick2, joystick3, joystick4,
`ifdef JTFRAME_PADDLE
    input   wire [ 7:0]  paddle_0, paddle_1, paddle_2, paddle_3,
`endif
    input   wire [ 1:0]  dial_x, dial_y,
`ifdef JTFRAME_MOUSE
    input   wire [15:0]  mouse_1p, mouse_2p,
    input   wire [ 1:0]  mouse_strobe,
`endif
`ifdef JTFRAME_LIGHTGUN
    input   wire [ 8:0]  gun_1p_x, gun_1p_y, gun_2p_x, gun_2p_y,
`endif
`ifdef JTFRAME_SPINNER
    input   wire [ 7:0]  spinner_1p, spinner_2p,
`endif
    input   wire [15:0]  joyana_l1, joyana_l2, joyana_l3, joyana_l4,
    input   wire [15:0]  joyana_r1, joyana_r2, joyana_r3, joyana_r4,
    // Sound control
    input   wire [ 5:0]  snd_en,
    input   wire [ 7:0]  snd_vol,
    // DIP switches
    input   wire [31:0]  status, dipsw,
    input           wire dip_pause, dip_test, service, tilt,
`ifdef JTFRAME_OSD_FLIP // splits the declaration because verilator doesn't handle the inout well
    input           wire dip_flip,
`else
    output           wire dip_flip,
`endif
    input   wire [ 1:0]  dip_fxlevel,
`ifdef JTFRAME_GAME_UART
    output          wire uart_tx,
    input           wire uart_rx,
`endif
    // Debug
`ifdef JTFRAME_STATUS
    input      wire [7:0] st_addr,
    output     wire [7:0] st_dout,
`endif
    input   wire [3:0]   gfx_en,
    input      wire [7:0] debug_bus,
    output     wire [7:0] debug_view,
    // Line-frame buffer. It can be used for object drawing (random access)
    // or for full line dump.
    // The memory holding the frame buffer depends on the target FPGA platform
`ifdef JTFRAME_LF_BUFFER
    output   wire [`JTFRAME_LF_VW-1:0] game_vrender,
    output   wire [`JTFRAME_LF_HW-1:0] game_hdump,
    output   wire [`JTFRAME_LF_HW-1:0] ln_addr,
    output   wire [15:0] ln_data,
    output          wire ln_done,
    output          wire ln_we,
    output          wire fb_keep,
    input           wire ln_hs, ln_vs, ln_lvbl,
    input    wire [15:0] ln_dout,
    input    wire [15:0] ln_pxl,
    input    wire [`JTFRAME_LF_VW-1:0] ln_v,
`endif
`ifdef JTFRAME_MR_GAME_DDR
    // DDR3 for the game logic (MiSTer only), on clk
    output   wire [ 7:0] ddr_burstcnt,
    output   wire [28:0] ddr_addr,
    output          wire ddr_rd,
    output          wire ddr_we,
    output   wire [ 7:0] ddr_be,
    output   wire [63:0] ddr_din,
    input           wire ddr_busy,
    input    wire [63:0] ddr_dout,
    input           wire ddr_dout_ready,
`endif
`ifdef JTFRAME_LF_ZOOM
    output   wire [ 8:0] h_step,
    output   wire [ 8:0] v_step,
`endif
`ifdef JTFRAME_SAVEGAME
    output            wire sav_change,
    output            wire sav_wait,
    output            wire sav_done,
    input      wire [ 1:0] sav_wr,
    input             wire sav_ack,
    output    wire [15:0]  sav_din,
    input     wire [15:0]  sav_dout,
    input     wire [15:0]  sav_addr,
`endif
