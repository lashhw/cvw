// ============================================================================
// Dual-DUT Cycle-by-Cycle Co-Simulation Testbench
// Compares unmodified Golden Wally (src/, config/rv32i/config.vh)
// against Minimal RV32I reading copy (rv32i_reading/src/, _min prefixed)
// ============================================================================

`include "config.vh"

module tb_cosim import cvw::*; ();

  `include "parameter-defs.vh"

  logic clk;
  logic reset_ext;
  logic ExternalStall;
  logic reset_golden, reset_min;

  // Unused external SoC interface signals for Golden wallypipelinedsoc
  logic [P.AHBW-1:0]   HRDATAEXT;
  logic                HREADYEXT, HRESPEXT;
  logic                HSELEXT;
  logic                HCLK, HRESETn;
  logic [P.PA_BITS-1:0] HADDR;
  logic [P.AHBW-1:0]   HWDATA;
  logic [P.XLEN/8-1:0] HWSTRB;
  logic                HWRITE;
  logic [2:0]          HSIZE, HBURST;
  logic [3:0]          HPROT;
  logic [1:0]          HTRANS;
  logic                HMASTLOCK, HREADY;
  logic [31:0]         GPIOIN, GPIOOUT, GPIOEN;
  logic                UARTSin, UARTSout;
  logic                SPIIn, SPIOut;
  logic [3:0]          SPICS;
  logic                SPICLK;
  logic                SDCIn, SDCCmd;
  logic [3:0]          SDCCS;
  logic                SDCCLK;
  logic [3:0]          PWMGPIO;

  assign HRDATAEXT     = '0;
  assign HREADYEXT     = 1'b1;
  assign HRESPEXT      = 1'b0;
  assign GPIOIN        = '0;
  assign UARTSin       = 1'b1;
  assign SPIIn         = 1'b0;
  assign SDCIn         = 1'b0;

  // Golden DUT: unmodified repository RTL elaborated with config/rv32i/config.vh
  wallypipelinedsoc #(P) golden(
    .clk, .reset_ext, .reset(reset_golden), .ExternalStall,
    .HRDATAEXT, .HREADYEXT, .HRESPEXT, .HSELEXT,
    .HCLK, .HRESETn, .HADDR, .HWDATA, .HWSTRB, .HWRITE,
    .HSIZE, .HBURST, .HPROT, .HTRANS, .HMASTLOCK, .HREADY,
    .GPIOIN, .GPIOOUT, .GPIOEN, .UARTSin, .UARTSout,
    .SPIIn, .SPIOut, .SPICS, .SPICLK,
    .SDCIn, .SDCCmd, .SDCCS, .SDCCLK, .PWMGPIO
  );

  // Minimal DUT: rv32i_reading/src/ with `_min` module suffix
  wallypipelinedsoc_min dut_min(
    .clk, .reset_ext, .ExternalStall, .reset(reset_min)
  );

  // Clock generation (10 ns period)
  initial clk = 1'b0;
  always #5 clk = ~clk;

  // Simulation parameters
  string       memfile;
  logic [31:0] tohost_addr;
  int unsigned max_cycles;
  int          stress_stall;
  logic [15:0] lfsr;
  int unsigned cycles;
  int unsigned mismatches;
  bit          done_seen;
  int unsigned drain_cnt;
  logic [31:0] tohost_val;
  logic [31:0] tohost_hi;

  initial begin
    memfile       = "";
    tohost_addr   = 32'd0;
    max_cycles    = 200000;
    stress_stall  = 0;
    ExternalStall = 1'b0;
    lfsr          = 16'hACE1;
    cycles        = 0;
    mismatches    = 0;
    done_seen     = 1'b0;
    drain_cnt     = 0;
    tohost_val    = 32'd0;
    tohost_hi     = 32'd0;

    if (!$value$plusargs("MEMFILE=%s", memfile) || memfile == "") begin
      $display("COSIM ERROR: Missing required +MEMFILE=<path>");
      $finish;
    end
    void'($value$plusargs("TOHOST=%h", tohost_addr));
    void'($value$plusargs("MAXCYCLES=%d", max_cycles));
    void'($value$plusargs("STRESS_STALL=%d", stress_stall));

    reset_ext = 1'b1;

    // Wait past t=0 so rom1p1r's initial preload completes before loading memfile
    #1;
    $readmemh(memfile, golden.core.ifu.irom.irom.bank.rom.ROM);
    $readmemh(memfile, golden.core.lsu.dtim.dtim.ram.ram.RAM);
    $readmemh(memfile, dut_min.core.ifu.irom.rom.ROM);
    $readmemh(memfile, dut_min.core.lsu.dtim.ram.ram.RAM);

    // Hold reset_ext high for 5 clock cycles so synchronizer propagates reset,
    // regfile latches clear, and IROM fetches the reset vector (0x80000000).
    repeat (5) @(posedge clk);
    @(negedge clk);
    reset_ext = 1'b0;
  end

  // Helper task for reporting mismatches consistently
  task automatic report_mismatch(input string sig, input logic [63:0] gval, input logic [63:0] mval);
    if (mismatches < 10) begin
      $display("MISMATCH cyc=%0d PCF=%08h InstrD=%08h sig=%s golden=%0h min=%0h",
               cycles, golden.core.ifu.PCF, golden.core.ifu.InstrD, sig, gval, mval);
    end
    mismatches++;
    if (mismatches >= 10) begin
      $display("COSIM FAIL cycles=%0d mismatches=%0d tohost=%0d (stopped after 10 mismatches)",
               cycles, mismatches, tohost_val);
      $finish;
    end
  endtask

  // Optional deterministic LFSR driving ExternalStall on negedge clk (+STRESS_STALL=1)
  // Exercises StallM, StallW, dtim.ce, ReadDataMWReg, and controlregM/W hold paths.
  always @(negedge clk) begin
    if (reset_ext || reset_golden || (stress_stall == 0)) begin
      lfsr          <= 16'hACE1;
      ExternalStall <= 1'b0;
    end else begin
      lfsr          <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
      ExternalStall <= (lfsr[2:0] == 3'b111) || (lfsr[3:0] == 4'b0110);
    end
  end

  // Cycle-by-cycle golden comparison
  wire [8:0] sf_golden = {
    golden.core.StallF, golden.core.StallD, golden.core.StallE, golden.core.StallM, golden.core.StallW,
    golden.core.FlushD, golden.core.FlushE, golden.core.FlushM, golden.core.FlushW
  };
  wire [8:0] sf_min = {
    dut_min.core.StallF, dut_min.core.StallD, dut_min.core.StallE, dut_min.core.StallM, dut_min.core.StallW,
    dut_min.core.FlushD, dut_min.core.FlushE, dut_min.core.FlushM, dut_min.core.FlushW
  };
  wire dtim_write_golden = golden.core.lsu.dtim.dtim.ce && golden.core.lsu.dtim.dtim.we;
  wire dtim_write_min    = dut_min.core.lsu.dtim.ce && dut_min.core.lsu.dtim.we;

  always @(posedge clk) begin
    if (!reset_ext) begin
      if (reset_golden !== reset_min) begin
        report_mismatch("reset", {63'b0, reset_golden}, {63'b0, reset_min});
      end else if (!reset_golden && !reset_min) begin
        cycles++;

        // 1. Unconditional per-cycle pipeline checks
        if (golden.core.ifu.PCF !== dut_min.core.ifu.PCF)
          report_mismatch("PCF", {32'b0, golden.core.ifu.PCF}, {32'b0, dut_min.core.ifu.PCF});

        if (golden.core.ifu.InstrD !== dut_min.core.ifu.InstrD)
          report_mismatch("InstrD", {32'b0, golden.core.ifu.InstrD}, {32'b0, dut_min.core.ifu.InstrD});

        if (golden.core.ifu.PCE !== dut_min.core.ifu.PCE)
          report_mismatch("PCE", {32'b0, golden.core.ifu.PCE}, {32'b0, dut_min.core.ifu.PCE});

        if (golden.core.ieu.PCSrcE !== dut_min.core.ieu.PCSrcE)
          report_mismatch("PCSrcE", {63'b0, golden.core.ieu.PCSrcE}, {63'b0, dut_min.core.ieu.PCSrcE});

        if (golden.core.ieu.IEUAdrE !== dut_min.core.ieu.IEUAdrE)
          report_mismatch("IEUAdrE", {32'b0, golden.core.ieu.IEUAdrE}, {32'b0, dut_min.core.ieu.IEUAdrE});

        if (sf_golden !== sf_min)
          report_mismatch("StallFlush{FDEMW,DEMW}", {55'b0, sf_golden}, {55'b0, sf_min});

        if (golden.core.ieu.c.RegWriteW !== dut_min.core.ieu.c.RegWriteW)
          report_mismatch("RegWriteW", {63'b0, golden.core.ieu.c.RegWriteW}, {63'b0, dut_min.core.ieu.c.RegWriteW});

        if (golden.core.ieu.c.RdW !== dut_min.core.ieu.c.RdW)
          report_mismatch("RdW", {59'b0, golden.core.ieu.c.RdW}, {59'b0, dut_min.core.ieu.c.RdW});

        if (golden.core.lsu.dtim.dtim.ce !== dut_min.core.lsu.dtim.ce)
          report_mismatch("dtim.ce", {63'b0, golden.core.lsu.dtim.dtim.ce}, {63'b0, dut_min.core.lsu.dtim.ce});

        if (golden.core.lsu.dtim.dtim.we !== dut_min.core.lsu.dtim.we)
          report_mismatch("dtim.we", {63'b0, golden.core.lsu.dtim.dtim.we}, {63'b0, dut_min.core.lsu.dtim.we});

        // 2. Qualified data checks
        if (golden.core.ieu.c.RegWriteW && (golden.core.ieu.c.RdW != 5'd0)) begin
          if (golden.core.ieu.c.ResultSrcW !== {2'b00, dut_min.core.ieu.c.ResultSrcW})
            report_mismatch("ResultSrcW", {61'b0, golden.core.ieu.c.ResultSrcW}, {63'b0, dut_min.core.ieu.c.ResultSrcW});
          if (golden.core.ieu.dp.ResultW !== dut_min.core.ieu.dp.ResultW)
            report_mismatch("ResultW", {32'b0, golden.core.ieu.dp.ResultW}, {32'b0, dut_min.core.ieu.dp.ResultW});
        end

        if (dtim_write_golden) begin
          if (golden.core.lsu.dtim.dtim.DTIMAdr !== dut_min.core.lsu.dtim.DTIMAdr)
            report_mismatch("dtim.DTIMAdr", {30'b0, golden.core.lsu.dtim.dtim.DTIMAdr}, {30'b0, dut_min.core.lsu.dtim.DTIMAdr});
          if (golden.core.lsu.dtim.dtim.ByteMaskM !== dut_min.core.lsu.dtim.ByteMaskM)
            report_mismatch("dtim.ByteMaskM", {60'b0, golden.core.lsu.dtim.dtim.ByteMaskM}, {60'b0, dut_min.core.lsu.dtim.ByteMaskM});
          if (golden.core.lsu.dtim.dtim.WriteDataM !== dut_min.core.lsu.dtim.WriteDataM)
            report_mismatch("dtim.WriteDataM", {32'b0, golden.core.lsu.dtim.dtim.WriteDataM}, {32'b0, dut_min.core.lsu.dtim.WriteDataM});
        end

        if (golden.core.ieu.c.ResultSrcW[0]) begin
          if (golden.core.lsu.ReadDataW !== dut_min.core.lsu.ReadDataW)
            report_mismatch("ReadDataW", {32'b0, golden.core.lsu.ReadDataW}, {32'b0, dut_min.core.lsu.ReadDataW});
        end

        // 3. Test completion via HTIF tohost store (ignore console putchar where tohost_hi[31:16] == 16'h0101)
        // Gated on dtim_write_* (ce && we) so stalled cycles do not trigger false completions.
        if (!done_seen) begin
          if (tohost_addr != 32'd0 && dtim_write_golden &&
              (golden.core.lsu.IEUAdrM == tohost_addr) &&
              (tohost_hi[31:16] != 16'h0101) &&
              (golden.core.WriteDataM != 32'd0)) begin
            tohost_val = golden.core.WriteDataM;
            done_seen  = 1'b1;
            drain_cnt  = 0;
            if (!(dtim_write_min &&
                  (dut_min.core.lsu.IEUAdrM == tohost_addr) &&
                  (dut_min.core.WriteDataM == tohost_val))) begin
              report_mismatch("tohost_store", {32'b0, tohost_val}, {32'b0, dut_min.core.WriteDataM});
            end
          end else if (tohost_addr != 32'd0 && dtim_write_golden &&
                       (golden.core.lsu.IEUAdrM == tohost_addr + 32'd4)) begin
            tohost_hi = golden.core.WriteDataM;
          end
        end else begin
          drain_cnt = drain_cnt + 1;
          if (drain_cnt >= 5) begin
            // 4. Final architectural register file check (rf[1..31])
            for (int r = 1; r < 32; r++) begin
              if (golden.core.ieu.dp.regf.rf[r] !== dut_min.core.ieu.dp.regf.rf[r])
                report_mismatch($sformatf("rf[%0d]", r),
                                {32'b0, golden.core.ieu.dp.regf.rf[r]},
                                {32'b0, dut_min.core.ieu.dp.regf.rf[r]});
            end
            if (tohost_val == 32'd1 && mismatches == 0)
              $display("COSIM PASS cycles=%0d mismatches=0 tohost=%0d", cycles, tohost_val);
            else
              $display("COSIM FAIL cycles=%0d mismatches=%0d tohost=%0d", cycles, mismatches, tohost_val);
            $finish;
          end
        end

        // 5. Timeout guard
        if (cycles >= max_cycles) begin
          $display("COSIM TIMEOUT cycles=%0d mismatches=%0d tohost=%0d", cycles, mismatches, tohost_val);
          $finish;
        end
      end
    end
  end

endmodule
