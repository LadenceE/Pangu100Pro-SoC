/* ============================================================
 * 统一存储模型（仿真用）
 *
 * - Harvard 风格：指令端口只读、数据端口读写，各一个端口，
 *   便于后续分别挂 I-Cache / D-Cache（见 docs/PLAN.md 阶段 5）。
 * - 两个端口均为**同步读**（1 周期延迟），与后续流水线时序一致。
 * - 数据端口支持 4 位字节使能（SB/SH/SW 共用）。
 * - 通过 load_hex() 装载 $readmemh 格式的镜像（scripts/elf2hex.py 生成）。
 *
 * 地址映射：BASE 起 MEM_BYTES 字节，默认 0x8000_0000 + 64KB，
 * 与 sw/common/link.ld 一致。
 * ============================================================ */

`default_nettype none

module mem_model #(
    parameter int unsigned        MEM_BYTES = 64 * 1024,
    parameter logic        [31:0] BASE      = 32'h8000_0000
) (
    input logic clk,

    /* 指令端口（只读） */
    input  logic        i_en,
    input  logic [31:0] i_addr,
    output logic [31:0] i_rdata,

    /* 数据端口（读写） */
    input  logic        d_en,
    input  logic        d_we,
    input  logic [ 3:0] d_be,
    input  logic [31:0] d_addr,
    input  logic [31:0] d_wdata,
    output logic [31:0] d_rdata
);

  localparam int unsigned WORDS = MEM_BYTES / 4;

  logic [31:0] mem[WORDS];

  /* ---------- 地址辅助 ---------- */

  function automatic logic in_range(input logic [31:0] a);
    return (a >= BASE) && (a < (BASE + 32'(MEM_BYTES)));
  endfunction

  function automatic int unsigned widx(input logic [31:0] a);
    return int'(a - BASE) >> 2;
  endfunction

  /* ---------- 同步读（1 周期延迟） ---------- */

  always_ff @(posedge clk) begin
    i_rdata <= (i_en && in_range(i_addr)) ? mem[widx(i_addr)] : 32'h0;
    d_rdata <= (d_en && in_range(d_addr)) ? mem[widx(d_addr)] : 32'h0;
  end

  /* ---------- 字节使能写 ---------- */

  always_ff @(posedge clk) begin
    if (d_en && d_we && in_range(d_addr)) begin
      for (int unsigned b = 0; b < 4; b++) begin
        if (d_be[b]) begin
          mem[widx(d_addr)][8*b+:8] <= d_wdata[8*b+:8];
        end
      end
    end
  end

  /* ---------- testbench 辅助（不消耗仿真周期） ---------- */

  function automatic logic [31:0] peek(input logic [31:0] a);
    return in_range(a) ? mem[widx(a)] : 32'h0;
  endfunction

  /* .tohost 段地址，由 sw/common/link.ld 固定 */
  function automatic logic [31:0] tohost_addr();
    return BASE + 32'h1000;
  endfunction

  task automatic load_hex(input string path);
    integer             fh;
    integer             n;
    integer             len;
    reg     [8*128-1:0] line;

    for (int unsigned i = 0; i < WORDS; i++) mem[i] = 32'h0;

    /* 先数有效行数：直接 $readmemh 到整个数组会因为文件比数组短而告警。
           注意 iverilog 不支持在 task 中 return，也不支持把 string 传给 $fgets，
           因此用 reg 向量接收，并按 $fgets 返回值判断（只含换行的空行返回 1）。 */
    n  = 0;
    fh = $fopen(path, "r");
    if (fh == 0) begin
      $display("ERROR load_hex: 无法打开 %s", path);
    end else begin
      len = $fgets(line, fh);
      while (len > 0) begin
        if (len > 1) n++;
        len = $fgets(line, fh);
      end
      $fclose(fh);

      if (n == 0) begin
        $display("ERROR load_hex: %s 无有效数据", path);
      end else if (n > WORDS) begin
        $display("ERROR load_hex: %s 需要 %0d 字，超过容量 %0d 字", path, n, WORDS);
      end else begin
        $readmemh(path, mem, 0, n - 1);
        $display("  load_hex: 装载 %0d 字，占用容量 %.1f%%", n, 100.0 * n / WORDS);
      end
    end
  endtask

endmodule

`default_nettype wire
