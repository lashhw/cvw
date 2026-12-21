// Minimal standalone Verilator testbench for rv32i_reading/src/.
module tb_rv32i;

  localparam string ABI[32] = '{
    "zero","ra","sp","gp","tp","t0","t1","t2",
    "s0","s1","a0","a1","a2","a3","a4","a5",
    "a6","a7","s2","s3","s4","s5","s6","s7",
    "s8","s9","s10","s11","t3","t4","t5","t6"
  };

  logic clk = 1'b0, reset_ext, reset;
  always #5 clk = ~clk;

  wallypipelinedsoc dut(.clk, .reset_ext, .ExternalStall(1'b0), .reset);

  string       memfile = "", vcd_file = "";
  logic [31:0] tohost_addr = 32'd0, tohost_val = 32'd0, tohost_hi = 32'd0;
  int unsigned max_cycles = 100000, cycles = 0, drain_cnt = 0;
  int          trace_en = 0;
  bit          done_seen = 1'b0;

  initial begin
    if (!$value$plusargs("MEMFILE=%s", memfile) || memfile == "") begin
      $display("SIM ERROR: missing +MEMFILE=<path>");
      $fatal(1);
    end
    void'($value$plusargs("TOHOST=%h", tohost_addr));
    void'($value$plusargs("MAXCYCLES=%d", max_cycles));
    void'($value$plusargs("VCD=%s", vcd_file));
    void'($value$plusargs("TRACE=%d", trace_en));

    if (vcd_file != "") begin
      $dumpfile(vcd_file);
      $dumpvars(0, tb_rv32i.dut);
    end

    reset_ext = 1'b1;
    // 1. Wait past t=0 so rom1p1r's initial preload completes, then load image into both IROM & DTIM.
    #1;
    $readmemh(memfile, dut.core.ifu.irom.rom.ROM);
    $readmemh(memfile, dut.core.lsu.dtim.ram.ram.RAM);

    // 2. Hold reset for 5 cycles so synchronizer, latch-based regfile, and reset-vector fetch settle.
    repeat (5) @(posedge clk);
    @(negedge clk);
    reset_ext = 1'b0;
  end

  wire dtim_write = dut.core.lsu.dtim.ce && dut.core.lsu.dtim.we;

  always @(posedge clk) begin
    if (!reset_ext && !reset) begin
      cycles++;

      // 3. Event-driven pipeline trace: only prints active hazards, memory ops, and writebacks.
      if (trace_en != 0) begin
        $write("cyc=%3d | F:%08h D:%08h E:%08h |",
          cycles, dut.core.ifu.PCF, dut.core.ifu.PCD, dut.core.ifu.PCE);
        if (dut.core.ieu.c.ForwardAE != 0 || dut.core.ieu.c.ForwardBE != 0)
          $write(" fwd=%0d,%0d", dut.core.ieu.c.ForwardAE, dut.core.ieu.c.ForwardBE);
        if (dut.core.StallD) begin
          if (dut.core.ieu.c.LoadStallD) $write(" STALL(load-use)");
          else                           $write(" STALL(store-load)");
        end
        if (dut.core.FlushD) $write(" FLUSH(D)");
        if (dut.core.FlushE) $write(" FLUSH(E)");
        if (dut.core.MemRWM == 2'b10) $write(" LD[%08h]", dut.core.lsu.IEUAdrM);
        if (dtim_write)               $write(" ST[%08h]=%08h", dut.core.lsu.IEUAdrM, dut.core.WriteDataM);
        if (dut.core.ieu.c.RegWriteW && dut.core.ieu.c.RdW != 0)
          $write(" WB:%s=%08h", ABI[dut.core.ieu.c.RdW], dut.core.ieu.dp.ResultW);
        $display("");
      end

      // 4. HTIF protocol: upper word 0x0101xxxx selects console putchar; otherwise exit code.
      if (tohost_addr != 32'd0 && dtim_write) begin
        if (dut.core.lsu.IEUAdrM == tohost_addr + 32'd4)
          tohost_hi = dut.core.WriteDataM;
        else if (dut.core.lsu.IEUAdrM == tohost_addr) begin
          if (tohost_hi[31:16] == 16'h0101)
            $write("%c", dut.core.WriteDataM[7:0]);
          else if (!done_seen && dut.core.WriteDataM != 32'd0) begin
            tohost_val = dut.core.WriteDataM;
            done_seen  = 1'b1;
          end
        end
      end

      if (done_seen) drain_cnt++;
      if (drain_cnt >= 5 || cycles >= max_cycles) begin
        for (int r = 1; r < 32; r++)
          if (dut.core.ieu.dp.regf.rf[r] != 32'd0)
            $display("  x%02d (%-4s) = 0x%08h", r, ABI[r], dut.core.ieu.dp.regf.rf[r]);
        if (done_seen && tohost_val == 32'd1) begin
          $display("SIM PASS cycles=%0d tohost=%0d", cycles, tohost_val);
          $finish;
        end else begin
          if (!done_seen) $display("SIM TIMEOUT cycles=%0d", cycles);
          else            $display("SIM FAIL cycles=%0d tohost=%0d", cycles, tohost_val);
          $fatal(1);
        end
      end
    end
  end

endmodule
