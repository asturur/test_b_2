`ifdef JTFRAME_SRAM
    output wire    [16:0]  sram_addr,
    output wire    [15:0]  sram_din,
    input wire     [15:0]  sram_dout,
    output wire            sram_wen,
    output wire    [ 1:0]  sram_dsn,
    input wire             sram_ok,
`endif
{{- range $k, $v := .Clocks }}
    {{- range $v }}
    input wire {{ .OutStr }}, // {{ .Comment }} Hz {{ end }}
{{end}}
    // Audio channels
    {{if .Audio.Mute}}output wire mute,
    {{end}}{{ range .Audio.Channels }}{{ if .Name }}{{ if .Stereo }}output wire {{ if not .Unsigned }}signed {{end}}{{ data_range . }} {{.Name}}_l,
    output wire {{ if not .Unsigned }}signed {{end}}{{ data_range . }} {{.Name}}_r,{{ else }}
    output wire {{ if not .Unsigned }}signed {{end}}{{ data_range . }} {{.Name}},{{ end }}{{end}}{{if .Rc_en}}
    output wire {{if gt .Filters 1}}[{{sub .Filters 1}}:0] {{end}}{{.Name}}_rcen,{{end}}{{ end}}{{ if eq (len .Audio.Channels) 0 }}
    // Sound output
`ifndef JTFRAME_STEREO
    output wire  signed [15:0] snd,
`else
    output wire  signed [15:0] snd_left, snd_right,
`endif
    output wire          sample,
{{ end }}
    // Memory ports
`ifdef JTFRAME_SDRAM_XL
    input wire   [23:0]  prog_addr,
`elsif JTFRAME_SDRAM_LARGE
    input wire   [22:0]  prog_addr,
`else
    input wire   [21:0]  prog_addr,
`endif
    input wire   [ 7:0]  prog_data,
    input wire           prog_we,
    input wire   [ 1:0]  prog_ba,
`ifdef JTFRAME_SDRAM_XL
    input wire   [26:0]  ioctl_addr,
`else
    input wire   [25:0]  ioctl_addr,
`endif
    input wire           prom_we,
{{- if .Download.Post_addr }}
`ifdef JTFRAME_SDRAM_XL
    output reg [23:0] post_addr,
`elsif JTFRAME_SDRAM_LARGE
    output reg [22:0] post_addr,
`else
    output reg [21:0] post_addr,
`endif
{{end}}
{{- if .Download.Pre_addr }}
    output reg [25:0] pre_addr,
{{end}}
{{- if .Download.Post_data }}
    output reg [ 7:0] post_data,
{{end}}
`ifdef JTFRAME_HEADER
    input wire           header,
`endif
`ifdef JTFRAME_IOCTL_RD
    input wire           ioctl_wr,
    output wire   [ 7:0] ioctl_din,
    input wire    [ 7:0] ioctl_dout, `endif
    input wire           ioctl_ram,
    input wire           ioctl_cart,
    // Explicit ports
{{- range .Ports}}
    {{if .Input}}input wire{{else}}output wire{{end}}   {{if .MSB}}[{{.MSB}}:{{.LSB}}]{{end}} {{.Name}},{{end }}
    // Buses to BRAM
{{ range $cnt, $bus:=.BRAM -}}
    {{- if .Rw }}{{if not .Din}}output wire   {{ data_range . }} {{.Name}}_din,{{end}}{{end}}
    {{- if .Dual_port.Name }}
    {{ if not .Dual_port.We }}output wire   {{ if eq .Data_width 16 }}[ 1:0]{{else}}      {{end}} {{.Dual_port.Name}}_we, // Dual port for {{.Dual_port.Name}}
    {{end}}{{else}}
    {{end}}
{{- end}}
{{- $first := true -}}
{{- range .SDRAM.Banks}}
{{- range .Buses}}
    {{- if $first}}
    // Buses to SDRAM{{$first = false}}{{else}},
{{end}}
    input wire    {{ data_range . }} {{.Name}}_data,{{if not .Cs}}
    output wire          {{.Name}}_cs,{{end}}{{if not .Addr }}
    output wire   {{ addr_range . }} {{.Name}}_addr,{{end}}
{{- if .Rw }}
    output wire          {{.Name}}_we,{{ if not .Din}}
    output wire   {{ data_range . }} {{.Name}}_din,{{end }}{{if not .Dsn}}
    output wire   [ 1:0] {{.Name}}_dsn,{{end}}{{end }}
    input wire           {{.Name}}_ok{{end}}
{{- end}}
{{- $last := len .SDRAM.Cache_lanes }}
{{- $last = sub $last 1}}
{{- range $k,$v := .SDRAM.Cache_lanes}}
    input wire    {{ data_range $v }} {{$v.Name}}_data,
    output wire          {{$v.Name}}_rd,
    output wire   {{ cache_line_addr_range $v }} {{$v.Name}}_addr,
    input wire           {{$v.Name}}_ok{{ if $v.Rw }},
    output wire          {{$v.Name}}_we,
    output wire   {{ data_range $v }} {{$v.Name}}_din,
    output wire   [{{ sub (byte_en_width $v.Data_width) 1 }}:0] {{$v.Name}}_dsn{{end}}{{ if $v.Flush.Enable }},
    input wire           {{$v.Name}}_flushing,
    input wire           {{$v.Name}}_flush_done,
    output wire          {{$v.Name}}_flush{{end}}{{ if ne $k $last }},{{end}}
{{- end}}
