// SPDX-License-Identifier: GPL-3.0-or-later
package platform.handheld

import chisel3._
import chisel3.util._

// Coordinates are in the stored raster, before the display turn.
class GameBubScaler(
  width: Int, height: Int, aspectX: Int, aspectY: Int,
  lcdWidth: Int, lcdHeight: Int, lcdLeft: Int, lcdRotated: Boolean,
  latency: Int, banked: Boolean, allowRotation: Boolean
) extends Module {
  require(width > 0 && height > 0 && aspectX > 0 && aspectY > 0)
  val io = IO(new Bundle {
    val x = Input(UInt(10.W))
    val y = Input(UInt(10.W))
    val hdmi = Input(Bool())
    val integer = Input(Bool())
    val rotation = Input(UInt(2.W))
    val vblank = Input(Bool())
    val bilinear = Output(Bool())
    val portrait = Output(Bool())
    val reverse = Output(Bool())
    val prefill = Output(Bool())
    val fractionX = Output(UInt(GameBubBilinear.precision.W))
    val fractionY = Output(UInt(GameBubBilinear.precision.W))
    val visible = Output(Bool())
    val read = Output(Bool())
    val address = Output(UInt(log2Ceil(width * height).W))
    val sourceX = Output(UInt(log2Ceil(width).W))
    val sourceY = Output(UInt(log2Ceil(height).W))
    val lineBufferCompatible = Output(Bool())
  })

  val integer = RegInit(false.B)
  when (io.vblank) { integer := io.integer }

  // Prefetch along the physical scan direction. During the back porch
  // the framework supplies negative positions modulo 1024.
  val scanAlongY = lcdRotated.B && !io.hdmi
  val filtered = if (banked) !integer else false.B
  val delay = Mux(filtered, (latency + GameBubBilinear.latency).U, latency.U)
  val x = Mux(scanAlongY, io.x, io.x + delay)
  val y = Mux(scanAlongY, io.y + delay, io.y)

  // Compute the ratio at elaboration. Round the step up so exact pixel
  // boundaries never round down. At most 720 steps, error < 1/720 pixel.
  def source(pos: UInt, src: Int, dst: Int): UInt = {
    val bits = 20
    val step = ((src.toLong << bits) + dst - 1) / dst
    (pos * step.U) >> bits
  }

  class Scan extends Bundle {
    val visible = Bool()
    val read = Bool()
    val sx = UInt(log2Ceil(width).W)
    val sy = UInt(log2Ceil(height).W)
    val fraction = UInt(GameBubBilinear.precision.W)
    val lineBufferCompatible = Bool()
  }

  def scan(w: Int, h: Int, left: UInt): Scan = {
    require(w <= 720 && h <= 480)
    val scale = (w / width).min(h / height).min(2)
    require(scale >= 1, s"Integer mode cannot fit ${width}x$height in ${w}x$h")
    // Keep source rows intact. Use the original fit when two copies
    // of each row cannot fit at the declared aspect, or on external SRAM.
    val doubleWidth = (2L * height * aspectX + aspectY / 2) / aspectY
    val doubleRows = banked && 2 * height <= h && doubleWidth <= w
    val arW = if (doubleRows) doubleWidth.toInt else math.min(w.toLong, h.toLong * aspectX / aspectY).toInt
    val arH = if (doubleRows) 2 * height else math.min(h.toLong, w.toLong * aspectY / aspectX).toInt
    require(arW > 0 && arH > 0)
    val intW = width * scale
    val intH = height * scale
    val x0 = left + Mux(integer, ((w - intW) / 2).U(10.W), ((w - arW) / 2).U(10.W))
    val y0 = Mux(integer, ((h - intH) / 2).U(10.W), ((h - arH) / 2).U(10.W))
    val winW = Mux(integer, intW.U, arW.U)
    val winH = Mux(integer, intH.U, arH.U)
    def inside(px: UInt, py: UInt): Bool =
      px >= x0 && px < x0 + winW && py >= y0 && py < y0 + winH

    val dx = x - x0
    val dy = y - y0
    val result = Wire(new Scan)
    result.visible := inside(io.x, io.y)
    result.read := inside(x, y)
    result.fraction := 0.U
    if (banked) {
      val pos = GameBubBilinear.coordinate(dx, width, arW, false.B)
      result.sx := Mux(integer, dx >> log2Ceil(scale), pos >> GameBubBilinear.precision)
      result.fraction := Mux(integer, 0.U, pos(GameBubBilinear.precision - 1, 0))
    } else {
      result.sx := Mux(integer, dx >> log2Ceil(scale), source(dx, width, arW))
    }
    result.sy := Mux(integer, dy >> log2Ceil(scale), source(dy, height, arH))
    result.lineBufferCompatible := winH >= (2 * height).U
    result
  }

  // Rev 4 and HDMI use the same visible area, so share the arithmetic.
  val normal = if (lcdWidth == 720 && lcdHeight == 480) {
    scan(720, 480, Mux(io.hdmi, 0.U, lcdLeft.U))
  } else {
    Mux(io.hdmi, scan(720, 480, 0.U), scan(lcdWidth, lcdHeight, lcdLeft.U))
  }
  val selected = WireDefault(normal)
  io.bilinear := filtered
  io.portrait := false.B
  io.reverse := false.B
  io.prefill := false.B
  io.fractionX := normal.fraction
  io.fractionY := 0.U
  if (allowRotation) {
    // Auto (reserved) and Off both use the normal path. A quarter turn
    // always fills the LCD height, independently of the integer setting.
    val rotation = RegInit(1.U(2.W))
    when (io.vblank) { rotation := io.rotation }
    val winW = (lcdHeight.toLong * aspectY / aspectX).toInt.min(lcdWidth)
    val left = lcdLeft + (lcdWidth - winW) / 2
    val dx = io.x - left.U
    val dy = io.y + (latency + GameBubBilinear.latency).U
    val u = GameBubBilinear.coordinate(dx, height, winW, !rotation(0))
    val v = GameBubBilinear.coordinate(dy, width, lcdHeight, rotation(0))
    val bits = GameBubBilinear.precision
    when (!io.hdmi && rotation(1)) {
      io.bilinear := true.B
      io.portrait := true.B
      io.reverse := rotation(0)
      selected.visible := dx < winW.U && io.y < lcdHeight.U
      selected.read := dx < winW.U && dy < lcdHeight.U
      selected.sx := v >> bits
      selected.sy := u >> bits
      if (width == 512) {
        when (dx < winW.U && dy >= (1024 - 32).U) {
          val skipped = Cat(dy(4, 0), 0.U(4.W))
          io.prefill := true.B
          selected.read := true.B
          selected.sx := Mux(rotation(0), ~skipped, skipped)
        }
      }
      io.fractionX := v(bits - 1, 0)
      io.fractionY := u(bits - 1, 0)
    }
  }
  io.visible := selected.visible
  io.read := selected.read
  io.address := Mux(selected.read, selected.sy * width.U + selected.sx, 0.U)
  io.sourceX := selected.sx
  io.sourceY := selected.sy
  io.lineBufferCompatible := normal.lineBufferCompatible
}
