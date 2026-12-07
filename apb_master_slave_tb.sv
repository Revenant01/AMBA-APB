`timescale 1ns/1ps
// Self-checking test of apb_master driving apb_slave:
// write all 16 locations, read them back, then check that an out-of-range access raises PSLVERR.
module apb_master_slave_tb;
  localparam AW = 8, DW = 8;

  logic          PCLK = 0, PRESETn = 0;
  logic          transfer_i = 0, rw_i = 0;
  logic [AW-1:0] wr_addr = 0, rd_addr = 0;
  logic [DW-1:0] wr_data = 0;
  logic [DW-1:0] rd_data;
  logic          slverr;
  wire           PSEL, PENABLE, PWRITE, PREADY, PSLVERR;
  wire  [AW-1:0] PADDR;
  wire  [DW-1:0] PWDATA, PRDATA;
  wire  [DW/8-1:0] PSTRB;
  int            errors = 0;

  always #5 PCLK = ~PCLK;

  apb_master #(.ADDR_WIDTH(AW), .DATA_WIDTH(DW)) u_master (
    .PCLK, .PRESETn, .transfer_i, .rw_i,
    .PADDR_i(wr_addr), .PWDATA_i(wr_data), .PSTRB_i(1'b1),
    .rd_addr_i(rd_addr), .rd_data_o(rd_data), .slverr_o(slverr),
    .PREADY, .PRDATA, .PSLVERR,
    .PSELx(PSEL), .PENABLE, .PWRITE, .PADDR, .PWDATA, .PSTRB);

  apb_slave #(.ADDR_WIDTH(AW), .DATA_WIDTH(DW)) u_slave (
    .PCLK, .PPRESETn(PRESETn), .PREADY_o(PREADY),
    .PWRITE_i(PWRITE), .PSEL_i(PSEL), .PENABLE_i(PENABLE),
    .PADDR_i(PADDR), .PWDATA_i(PWDATA), .PRDATA_o(PRDATA), .PSLVERR_o(PSLVERR));

  // Start one transfer and wait until the master is back in IDLE.
  task automatic do_transfer(input logic write, input logic [AW-1:0] addr, input logic [DW-1:0] data);
    @(negedge PCLK);
    rw_i = write; transfer_i = 1;
    if (write) begin wr_addr = addr; wr_data = data; end else rd_addr = addr;
    @(negedge PCLK); transfer_i = 0;
    do @(posedge PCLK); while (!(PENABLE && PREADY));
    @(negedge PCLK);
  endtask

  // Protocol check: PENABLE only while PSEL, and address/control stable across SETUP -> ACCESS.
  logic [AW-1:0] setup_addr; logic setup_write;
  always @(posedge PCLK) if (PRESETn) begin
    if (PENABLE && !PSEL) begin errors++; $display("ERROR: PENABLE without PSEL"); end
    if (PSEL && !PENABLE) begin setup_addr <= PADDR; setup_write <= PWRITE; end
    if (PSEL && PENABLE && (PADDR !== setup_addr || PWRITE !== setup_write)) begin
      errors++; $display("ERROR: address/control changed between SETUP and ACCESS");
    end
  end

  initial begin
    repeat (3) @(posedge PCLK);
    PRESETn = 1;

    for (int a = 0; a < 16; a++) do_transfer(1, a, 8'hA0 ^ (a * 8'd7));

    for (int a = 0; a < 16; a++) begin
      do_transfer(0, a, '0);
      if (rd_data !== (8'hA0 ^ (a * 8'd7)) || slverr) begin
        errors++; $display("ERROR: read addr %0d got %h, expected %h", a, rd_data, 8'hA0 ^ (a * 8'd7));
      end
    end

    do_transfer(1, 8'd20, 8'h55);
    if (!slverr) begin errors++; $display("ERROR: no PSLVERR on out-of-range write"); end
    do_transfer(0, 8'd3, '0);
    if (slverr || rd_data !== (8'hA0 ^ (3 * 8'd7))) begin errors++; $display("ERROR: error flag or data wrong after recovery"); end

    if (errors == 0) $display("PASS: 16 writes, 16 read-backs, PSLVERR on out-of-range access");
    else             $display("FAIL: %0d errors", errors);
    $finish;
  end

  initial begin #100000; $display("FAIL: timeout"); $finish; end
endmodule
