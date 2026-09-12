/* ============================================================
 * 参考存储模型（单周期核专用，支持非对齐访问）
 *
 * 与 mem_model.sv 的区别：
 *   mem_model.sv  —— 字寻址、同步读（1 周期延迟），给流水线核用
 *   mem_async.sv  —— 双字窗口组合读，给单周期核用
 * 单周期核必须组合读：取指若占一个周期就做不成单周期了。
 *
 * 【非对齐访问怎么支持】
 * 读：返回 `{下一个字, 对齐字} >> (8*addr[1:0])`，
 *     即"从 d_addr 起的连续 4 字节"，core 直接取低 8/16/32 位即可，
 *     **不需要任何对齐判断**。
 * 写：d_be 是相对"包含 d_addr 的对齐字"的 8 位字节使能，
 *     d_wdata 是 64 位窗口数据。一次时钟沿可跨字写入。
 *
 * 这让 rv32ui-p-ma_data（要求非对齐可用）与 rv32mi-p-ma_addr
 * （明确接受"正确取值"或"精确陷入"）能同时通过。
 *
 * ⚠️ 为什么不用字节数组：字节数组的组合读会被 iverilog 展开成
 *    8 × 65536 项的 mux，编译直接卡死（实测 >60s 未完成）。
 *    字数组 + 窗口移位只需 2 个字 mux + 1 个桶形移位器。
 *
 * ⚠️ 硬件实现提示：映射到 FPGA Block RAM 时非对齐的字访问会跨两个
 *    存储字，单周期内做不到。阶段 2 之后必须二选一：
 *      (a) 拆成两次访问（非对齐时停一拍）
 *      (b) 对非对齐访问陷入，由软件模拟
 *    本模型是**仿真参考模型**，不代表最终硬件时序。
 * ============================================================ */

`default_nettype none

module mem_async #(
    parameter int unsigned        MEM_BYTES = 64 * 1024,
    parameter logic        [31:0] BASE      = 32'h8000_0000
) (
    input logic clk,

    /* 指令端口（对齐字读，指令永远 4 字节对齐） */
    input  logic [31:0] i_addr,
    output logic [31:0] i_rdata,
    output logic        i_error,

    /* 数据端口 */
    input  logic [31:0] d_addr,
    input  logic        d_we,
    input  logic [ 7:0] d_be,     /* 相对 d_addr 所在对齐字的 8 字节使能 */
    input  logic [63:0] d_wdata,  /* 对应的 8 字节数据 */
    output logic [31:0] d_rdata,  /* 从 d_addr 起的 4 字节 */
    output logic        d_error
);

  localparam int unsigned WORDS = MEM_BYTES / 4;

  logic [31:0] mem[WORDS];

  function automatic logic in_range(input logic [31:0] a);
    return (a >= BASE) && (a < (BASE + 32'(MEM_BYTES)));
  endfunction

  function automatic int unsigned widx(input logic [31:0] a);
    return int'(a - BASE) >> 2;
  endfunction

  /* ---------- 读端口 ----------
     ⚠️ 存储器数组的读取必须直接写在 always_comb 里，**不能包在函数里**。
     iverilog 不会因为"函数内部读过的数组元素"被写入而重新触发连续赋值，
     结果读端口会永远停在镜像初值上（表现为：store 明明落盘了，紧跟的
     load 却读回旧值）。这个坑很隐蔽 —— 只有当测试的期望值与 tdat 初值
     不同时才会暴露。 */
  logic [31:0] wbase;
  assign wbase = {d_addr[31:2], 2'b00};

  logic [31:0] i_word, d_w0, d_w1;

  always_comb begin
    i_word = in_range(i_addr) ? mem[widx(i_addr)] : 32'h0;
    d_w0   = in_range(wbase) ? mem[widx(wbase)] : 32'h0;
    d_w1   = in_range(wbase + 32'd4) ? mem[widx(wbase)+1] : 32'h0;
  end

  /* 指令端口（对齐字读） */
  assign i_rdata = i_word;
  assign i_error = ~(in_range(i_addr) && in_range(i_addr + 32'd3));

  /* 数据端口：右移掉窗口内偏移，低 4 字节即"从 d_addr 起的 4 字节" */
  assign d_rdata = {d_w1, d_w0} >> (8 * d_addr[1:0]);
  assign d_error = ~(in_range(d_addr) && in_range(d_addr + 32'd3));

  /* ---------- 字节使能写（可跨字） ---------- */
  always_ff @(posedge clk) begin
    if (d_we) begin
      for (int unsigned i = 0; i < 8; i++) begin
        if (d_be[i] && in_range(wbase + 32'(i))) begin
          if (i < 4) begin
            mem[widx(wbase)][8*i+:8] <= d_wdata[8*i+:8];
          end else begin
            mem[widx(wbase)+1][8*(i-4)+:8] <= d_wdata[8*i+:8];
          end
        end
      end
    end
  end

  /* ---------- testbench 辅助 ---------- */
  /* peek 只在 testbench 的过程上下文里调用，每次调用都会重新求值，
     所以放在函数里是安全的（与上面的连续赋值场景不同）。 */
  function automatic logic [31:0] peek(input logic [31:0] a);
    logic [31:0] base_a;
    logic [31:0] w0, w1;
    base_a = {a[31:2], 2'b00};
    w0 = in_range(base_a) ? mem[widx(base_a)] : 32'h0;
    w1 = in_range(base_a + 32'd4) ? mem[widx(base_a)+1] : 32'h0;
    return {w1, w0} >> (8 * a[1:0]);
  endfunction

  task automatic load_hex(input string path);
    integer             fh;
    integer             n;
    integer             len;
    reg     [8*128-1:0] line;

    for (int unsigned i = 0; i < WORDS; i++) mem[i] = 32'h0;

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
      end
    end
  endtask

endmodule

`default_nettype wire
