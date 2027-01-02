// SPDX-License-Identifier: GPL-3.0-or-later
package platform.handheld

import chisel3._
import chisel3.util._
import lib.mem.MemoryInterface
import net.gamebub.framework.interface.SramV0
import xilinx.{XpmCdcHandshake, XpmCdcSingle, XpmCdcSyncRst, XpmFifoAsync}

// The framework still owns frame presentation, scaling, filtering and the OSD.
class Framebuffer(width: Int, height: Int, bits: Int, external: Boolean, banked: Boolean, allowRotation: Boolean) extends Module {
  val latency = if (external) 4 else 3
  val aw = log2Ceil(width * height)
  val spiBits = if (bits > 16) 32 else 16
  val io = IO(new Bundle {
    val av = Input(Clock())
    val write = Input(Bool())
    val writePage = Input(UInt(1.W))
    val writeX = Input(UInt(log2Ceil(width).W))
    val writeY = Input(UInt(log2Ceil(height).W))
    val writePixel = Input(UInt(bits.W))
    val completed = Input(UInt(1.W))
    val readyFrame = Output(UInt(1.W))
    val displayRead = Input(Bool())
    val displayPage = Input(UInt(1.W))
    val displayAddress = Input(UInt(aw.W))
    val displayX = Input(UInt(log2Ceil(width).W))
    val displayY = Input(UInt(log2Ceil(height).W))
    val portrait = Input(Bool())
    val reverse = Input(Bool())
    val prefill = Input(Bool())
    val fractionX = Input(UInt(GameBubBilinear.precision.W))
    val pixel = Output(UInt(bits.W))
    val neighbors = Output(Vec(3, UInt(bits.W)))
    val host = new MemoryInterface(24, spiBits)
    val sram = if (external) Some(new SramV0()) else None
  })

  val hostRead = io.host.enable && !io.host.write
  val hostAddress = (io.host.address >> log2Ceil(spiBits / 8))(aw - 1, 0)

  val writeAddress = (io.writeY * width.U + io.writeX)(aw - 1, 0)
  io.neighbors := DontCare
  if (!external) {
    withClock(io.av) {
      io.readyFrame := XpmCdcSingle(clock, io.completed.asBool).asUInt
    }
    val stage = RegInit(0.U(2.W))
    val waitForWrite = WireDefault(false.B)
    when (!io.host.enable || stage === 2.U) { stage := 0.U }
      .elsewhen (!waitForWrite) { stage := stage + 1.U }
    io.host.done := stage === 2.U
    if (banked) {
      // Both frames share two frame-sized memories. At a linear address
      // the page bit selects opposite banks. Either neighbor flips bank.
      def bank(page: UInt, x: UInt, y: UInt): Bool = page(0) ^ x(0) ^ y(0)
      val writeBank = bank(io.writePage, io.writeX, io.writeY)
      // The SPI address is still linear. Divide by the constant stride
      // with a rounded-up reciprocal, exact over the full address range.
      val shift = Integer.numberOfTrailingZeros(width)
      val divisor = width >> shift
      val high = hostAddress >> shift
      val k = high.getWidth + log2Ceil(divisor)
      val reciprocal = ((1L << k) + divisor - 1) / divisor
      val hostY = (high * reciprocal.U) >> k
      val hostXParity = if (width % 2 == 0) hostAddress(0) else hostAddress(0) ^ hostY(0)
      val hostBank = RegEnable(bank(io.completed, hostXParity, hostY), stage === 0.U)
      val conflict = io.write && writeBank === hostBank
      waitForWrite := stage === 1.U && hostRead && conflict
      val memories = Seq.fill(2) {
        SRAM(width * height, UInt(bits.W), readPortClocks = Seq(io.av),
          writePortClocks = Seq(), readwritePortClocks = Seq(clock))
      }
      val hostPixels = memories.zipWithIndex.map { case (ram, i) =>
        val port = ram.readwritePorts(0)
        val write = io.write && writeBank === i.U
        val read = hostRead && stage === 1.U && hostBank === i.U
        port.enable := write || read
        port.isWrite := write
        port.address := Mux(write, writeAddress, hostAddress)
        port.writeData := io.writePixel
        port.readData
      }
      io.host.dataRead := Mux(hostBank, hostPixels(1), hostPixels(0))

      withClock(io.av) {
        // Fetch the leading sample in the direction of travel. In portrait
        // the other port supplies the row below, otherwise the pixel to the right.
        val portrait = if (allowRotation) io.portrait else false.B
        val reverse = portrait && io.reverse
        val advance = portrait && !reverse && io.fractionX.orR && !io.prefill
        val x = io.displayX + advance
        val y = io.displayY
        val origin = bank(io.displayPage, x, y)
        val base = (y * width.U + x)(aw - 1, 0)
        val edge = Mux(portrait, y === (height - 1).U, x === (width - 1).U)
        val next = base + Mux(portrait, width.U, 1.U)
        val pixels = memories.zipWithIndex.map { case (ram, i) =>
          val port = ram.readPorts(0)
          val primary = origin === i.U
          port.enable := io.displayRead && (primary || !edge)
          port.address := Mux(primary || edge, base, next)
          port.data
        }
        val swap = RegNext(origin)
        val first = Mux(swap, pixels(1), pixels(0))
        val second = Mux(RegNext(edge), first, Mux(swap, pixels(0), pixels(1)))
        val pair = Cat(second, first)
        val taps = WireDefault(VecInit(first, second, first, second))
        if (allowRotation) {
          // A repeated source coordinate only changes the weights. Seed
          // from the first return of each new scan, never the preceding line.
          val returned = RegNext(io.displayRead && portrait && !io.prefill)
          val lastValid = RegNext(returned)
          val returnedX = RegNext(x)
          val lastX = RegEnable(returnedX, returned)
          val current = RegEnable(pair, returned)
          val previous = RegEnable(current, returned && returnedX =/= lastX)
          val adjacent = WireDefault(Mux(returnedX === lastX, previous, current))
          val backwards = RegNext(reverse)
          if (width > 480) {
            require(width == 512, "Expected 512 to 480 for portrait reduction")
            // At 16:15, the leading index skips positions 0,16,...,496.
            // Read those pairs during the back porch in traversal order.
            val extras = Mem(32, UInt((2 * bits).W))
            val position = Mux(backwards, ~returnedX, returnedX)
            when (RegNext(io.prefill)) { extras.write(position(8, 4), pair) }
            when (position(3, 0) === 1.U) { adjacent := extras(position(8, 4)) }
          } else {
            when (!lastValid) { adjacent := pair }
          }
          val other = Mux(RegNext(io.fractionX.orR), adjacent, pair)
          val left = Mux(backwards, pair, other)
          val right = Mux(backwards, other, pair)
          when (returned) {
            taps := VecInit(left(bits-1, 0), right(bits-1, 0),
              left(2*bits-1, bits), right(2*bits-1, bits))
          }
        }
        val aligned = RegNext(RegNext(taps))
        io.pixel := aligned(0)
        io.neighbors := VecInit(aligned.drop(1))
      }
    } else {
      val ram = Seq.fill(2) {
        SRAM(width * height, UInt(bits.W), readPortClocks = Seq(io.av),
          writePortClocks = Seq(), readwritePortClocks = Seq(clock))
      }
      for ((page, i) <- ram.zipWithIndex) {
        val display = page.readPorts(0)
        display.enable := io.displayPage === i.U
        display.address := io.displayAddress

        val port = page.readwritePorts(0)
        val write = io.write && io.writePage === i.U
        port.enable := write || (hostRead && io.completed === i.U)
        port.isWrite := write
        port.address := Mux(write, writeAddress, hostAddress)
        port.writeData := io.writePixel
      }
      withClock(io.av) {
        val pixels = ram.map(page => RegNext(RegNext(page.readPorts(0).data)))
        io.pixel := Mux(io.displayPage.asBool, pixels(1), pixels(0))
      }

      // Keep the framework's two-cycle SPI read from the completed page.
      val data = ram.map(page => RegNext(page.readwritePorts(0).readData))
      io.host.dataRead := Mux(io.completed.asBool, data(1), data(0))
    }
  } else {
    // One 16-bit SRAM word per pixel. The high address bit selects the page.
    def address(page: UInt, offset: UInt): UInt = Cat(page, offset.pad(17))

    val avReset = withClock(io.av) { XpmCdcSyncRst(reset) }
    val bus = Module(new ExtModule(Map("BITS" -> bits)) {
      override val desiredName = "jtframe_gamebub_fb"
      val port = FlatIO(new Bundle {
        val clk = Input(Clock())
        val rst = Input(Bool())
        val display = Input(Bool())
        val address = Input(UInt(18.W))
        val pixel = Output(UInt(bits.W))
        val valid = Input(Bool())
        val pop = Output(Bool())
        val waddr = Input(UInt(18.W))
        val wdata = Input(UInt(bits.W))
        val host = Input(Bool())
        val haddr = Input(UInt(18.W))
        val hdata = Output(UInt(bits.W))
        val hdone = Output(Bool())
        val sram = new SramV0()
      })
    }).port
    bus.clk := io.av
    bus.rst := avReset.asBool
    bus.display := io.displayRead
    bus.address := address(io.displayPage, io.displayAddress)
    io.pixel := bus.pixel
    io.sram.get <> bus.sram

    val fifo = Module(new XpmFifoAsync(new Bundle {
      val marker = Bool()
      val address = UInt(18.W)
      val pixel = UInt(bits.W)
    }, 1024)).io
    val marker = io.completed =/= RegNext(io.completed, 0.U)
    fifo.writeClock := clock
    fifo.readClock := io.av
    fifo.reset := reset.asBool
    fifo.writeEnable := (io.write || marker) && !fifo.writeResetBusy && !fifo.full
    fifo.dataIn.marker := marker
    fifo.dataIn.address := Mux(marker, io.completed, address(io.writePage, writeAddress))
    fifo.dataIn.pixel := io.writePixel
    val valid = !fifo.empty && !fifo.readResetBusy
    bus.valid := valid && !fifo.dataOut.marker
    bus.waddr := fifo.dataOut.address
    bus.wdata := fifo.dataOut.pixel
    fifo.readEnable := valid && (fifo.dataOut.marker || bus.pop)
    io.readyFrame := withClockAndReset(io.av, avReset) {
      RegEnable(fifo.dataOut.address(0), false.B, valid && fifo.dataOut.marker)
    }

    // One SPI read can be in flight. Hold each payload until the receiving
    // domain has acknowledged it and the handshake is ready to rearm.
    val request = withClock(io.av) { Module(new XpmCdcHandshake(UInt(18.W))) }.io
    val response = Module(new XpmCdcHandshake(UInt(bits.W))).io
    val sent = RegInit(false.B)
    val send = RegInit(false.B)
    val launch = hostRead && !sent && !send && !request.sourceReceived
    when (launch) { sent := true.B; send := true.B }
    when (request.sourceReceived) { send := false.B }
    when (io.host.done) { sent := false.B }
    request.sourceClock := clock
    request.sourceInput := RegEnable(address(io.completed, hostAddress), launch)
    request.sourceSend := send
    request.destAck := DontCare
    io.host.done := response.destRequest || (io.host.enable && io.host.write)
    io.host.dataRead := response.destOutput
    response.sourceClock := io.av
    response.destAck := DontCare
    withClockAndReset(io.av, avReset) {
      val pending = RegInit(false.B)
      val returning = RegInit(false.B)
      when (request.destRequest) { pending := true.B }
      when (bus.hdone) { pending := false.B; returning := true.B }
      when (response.sourceReceived) { returning := false.B }
      bus.host := pending && !returning && !response.sourceReceived
      bus.haddr := request.destOutput
      response.sourceInput := RegEnable(bus.hdata, bus.hdone)
      response.sourceSend := returning
    }
  }
}
