// SPDX-License-Identifier: GPL-3.0-or-later
package platform.handheld

import chisel3._
import chisel3.util._
import lib.video.ColorRGB

object GameBubBilinear {
  val precision = 9
  val latency = 2

  // Map destination pixel centers to source pixel centers. Clamp before
  // reversing so both directions use the same increasing 2x2 neighborhood.
  def coordinate(pos: UInt, src: Int, dst: Int, reverse: Bool): UInt = {
    val bits = 21
    val step = ((src.toLong << bits) + dst / 2) / dst
    val half = 1L << (bits - 1)
    val rounding = half >> precision
    val phase = pos * step.U +& (step / 2 + rounding).U
    val raw = (phase - half.U) >> (bits - precision)
    val last = ((src - 1) << precision).U
    val clamped = Mux(phase < half.U, 0.U, Mux(raw > last, last, raw))
    Mux(reverse, last - clamped, clamped)
  }
}

// Align weights with the synchronous framebuffer. Keep the fractional
// product through both axes and round only once per expanded RGB channel.
class GameBubBilinear(depth: Int, readLatency: Int) extends Module {
  import GameBubBilinear._
  val io = IO(new Bundle {
    val pixels = Input(Vec(4, UInt((3 * depth).W)))
    val fractionX = Input(UInt(precision.W))
    val fractionY = Input(UInt(precision.W))
    val color = Output(ColorRGB(8))
  })
  val fx = ShiftRegister(io.fractionX, readLatency)
  val fy = ShiftRegister(io.fractionY, readLatency + 1)
  val rgb = io.pixels.map(_.asTypeOf(ColorRGB(depth)).convertTo(ColorRGB(8)))

  def mix(a: UInt, b: UInt, t: UInt, width: Int): UInt = {
    val delta = b.zext - a.zext
    val sum = (a << precision).zext + delta * t.zext
    sum.asUInt(width + precision - 1, 0)
  }

  def channel(get: ColorRGB => UInt): UInt = {
    val top = RegNext(mix(get(rgb(0)), get(rgb(1)), fx, 8))
    val bottom = RegNext(mix(get(rgb(2)), get(rgb(3)), fx, 8))
    val value = mix(top, bottom, fy, 8 + precision)
    RegNext((value + (1 << (2 * precision - 1)).U) >> (2 * precision))
  }
  io.color.r := channel(_.r)
  io.color.g := channel(_.g)
  io.color.b := channel(_.b)
}
