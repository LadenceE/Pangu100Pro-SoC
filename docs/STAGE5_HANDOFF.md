# 阶段 5（2 路组相联 Cache）进行中交接

> 最后更新：阶段 5 第一次尝试收尾时。**工作树已恢复到 HEAD（绿），
> 未完成的集成工作全部归档在 `.wip-stage5/`。**
> 读这份文档前先读 `docs/HANDOFF.md`。

---

## 0. 一句话现状

阶段 0–4 仍然全绿（`make check-full` 通过）。**阶段 5 没有完成**：
Cache 的三块 RTL 写完了、lint 干净、结构经过论证，但**集成进流水线时
被一个 iverilog 端口级问题卡住**（见 §3）。为了不把仓库留在红的
状态，我把工作树恢复到了 HEAD，并把全部阶段性成果归档在 `.wip-stage5/`。

---

## 1. `.wip-stage5/` 里有什么

| 文件 | 内容 | 状态 |
|---|---|---|
| `stage5-wip.patch` | 对 7 个已跟踪文件的完整改动（可直接 `git apply`） | 已验证能用，1336 行 |
| `i_cache.sv` | 2 路组相联只读 I-Cache，LRU | lint 干净，**未在整机验证** |
| `d_cache.sv` | write-back + write-allocate D-Cache，LRU，写回 FSM | lint 干净，**未在整机验证** |
| `cache_ctrl.sv` | 路由 / refill 仲裁 / CSR(0x7C0-0x7C3) / 排空-失效序列 | lint 干净，**未在整机验证** |
| `line_mem.sv` | 行填充突发 + 行写回时序层（参数化 LAT/GAP） | **已单独验证** |
| `rv32i_pipeline.sv` / `rv32i_core.sv` / `tb_rv32i_core.sv` | 集成版（出问题的版本） | 备份供对照 |

恢复方式：

```bash
cd /home/ladence/projects/Pangu100Pro-SoC
git apply .wip-stage5/stage5-wip.patch
cp .wip-stage5/{i_cache,d_cache,cache_ctrl}.sv rtl/cache/
cp .wip-stage5/line_mem.sv sim/model/
```

---

## 2. 已经**验证通过**的部分（这些是真实成果，别推翻）

把补丁应用后，下面这些改动是**独立可验证**的：

### 2.1 `mem_model` 分层重构（已通过 42/42 + 16/16）

原来 `mem_model` 既是"理想存储器"又隐含时序。现在拆成两层：

```
mem_model  —— 理想组合存储器（单字读、字节使能写、整行写）★不含任何时序
line_mem   —— 唯一体现硬件时序的地方（行填充突发 + 行写回）
```

`line_mem` 参数化：`BEATS` / `LAT_CYCLES` / `GAP_CYCLES`，可以做
**"突发 vs 单次传输"的效率对比实验**（赛题提分点），改 GAP 就能出数据。

**验证**：单周期核直连新版 `mem_model`，rv32ui 42/42 + rv32mi 16/16
全过 —— 说明这层重构是行为等价的。

### 2.2 LSU 双 phase 拆分 + `dmem_ready` 握手（已通过 42/42 + 16/16）

核对外只发**对齐字访问**；非对齐 load/store 拆成两拍：

```
phase0: addr            , be = mem_be[3:0], wdata = mem_store_data_q[31:0]
phase1: addr + 4        , be = mem_be[7:4], wdata = mem_store_data_q[63:32]
```

`dmem_ready` 拉低时冻结整条流水线（PC / IF-ID / ID-EX / EX-MEM 全保持），
MEM 的地址与字节使能不变、指令原地重发 —— 因为"MEM 提交"就是
`wb_valid_q <= mem_valid_q`，冻结 MEM 天然让写回时序正确。

**验证**：单周期核跑通全量（它不使用 ready，但共用同一套存储接口）。

### 2.3 三个 Cache 模块的结构（lint 干净）

- `i_cache.sv`：**命中单拍**（IDLE 当拍组合比较 tag + 读阵列，ready=1），
  miss 时 `FILL → DONE` 填充后重放。**刻意不做"注册查找"拍** —— 那会让
  取指变 2 拍一次，整机周期数相对阶段 2-4 基线整体偏移，A/B 对比失效。
- `d_cache.sv`：**命中单拍完成**；miss 走 `WB(可选) → REFILL → COMMIT`。
  **不需要请求队列** —— 因为 ready=0 冻结 MEM 级，核的 `dmem_addr/be/wdata`
  在此期间保持不变，只需把这条请求锁进 `cap_*`，处理完再合并 store。
  ⚠️ 合并 store 必须用锁存的 `cap_addr`，不能用端口 `addr`（放行那一拍它可能已变）。
- `cache_ctrl.sv`：路由（可缓存区 + 使能 → Cache，否则 bypass）、refill 仲裁
  （I$ 优先）、CSR、以及**使能位切换 / fence.i 的排空-失效序列**。

**CSR 定义**（机器模式自定义区间，已确认 0x7C0 未被占用）：

| 地址 | 名字 | 语义 |
|---|---|---|
| 0x7C0 | `mcachectrl` | RW[1:0]=使能（I$=bit0, D$=bit1）；RO[2]=BUSY [3]=DONE |
| 0x7C1 | `mcachehit` | {I$命中[31:16], D$命中[15:0]}，读不清零 |
| 0x7C2 | `mcachemiss` | {I$缺失[31:16], D$缺失[15:0]} |
| 0x7C3 | `mcachemisc` | {D$写回行数[31:16], D$脏行数[15:0]} |

---

## 3. ⚠️ 卡住的地方（下次从这里开始）

### 症状

集成后取指恒为 X，第 2 条指令就报 `instruction access fault`。
逐层探针显示：

```
ctrl.imem_rd  = 30401073   ← cache_ctrl 的输出端口，正确
pipe.imem_rd  = 30401073   ← 用显式中间线接进来，也正确
core.imem_rd  = xxxxxxxx   ← rv32i_core 的 imem_rdata 输入端口，X
tb.imem_rd    = xxxxxxxx
```

同时 iverilog 报：

```
warning: input port imem_rdata is coerced to inout.
warning: input port imem_error is coerced to inout.
warning: input port dmem_rdata is coerced to inout.
warning: input port dmem_error is coerced to inout.
warning: input port dmem_ready is coerced to inout.
```

### 已经排除的可能

- **不是** `cacheable()` 的 X 传播 —— 已改成逐位比较（X 只会让它判 0，
  安全走 bypass）。**这个修法要保留**，是真实缺陷。
- **不是** cache_ctrl 的逻辑错 —— 它的输出端口值是对的。
- **不是**端口名写错 —— 用 `.imem_rdata(cache_imem_rdata)` 接显式中间线
  也一样，中间线的值是**对的**。
- **不是**缺少 `.imem_valid()` 连接 —— 那个已经补上了（补上之前是另一个
  症状：PC 完全不动）。

### 最可疑的方向（下次优先查）

`rv32i_core.sv` 里 **两个 generate 分支都在写同一批名字**：

```systemverilog
if (PIPELINED) begin : g_pipe
    rv32i_pipeline u_dut ( .imem_rdata(imem_rdata), ... );   // 子模块输出→父端口
end else begin : g_single
    assign imem_rdata = m_...;                                // (曾经) 父端口被 assign
    rv32i_single u_dut ( .imem_rdata(imem_rdata), ... );      // 同一个端口又是子模块输入
end
```

两处都在"用"同一个端口名，而 `imem_rdata` 在 `g_pipe` 里是被驱动、
在 `g_single` 里是驱动别人 —— iverilog 把它统一当成 inout 处理，
于是 `g_pipe` 分支里父模块端口不再传播子模块的输出。

**建议的验证/修法**（按顺序试）：

1. **先做最小复现**：`build/probe/probe2.sv` 那个模式（core + ctrl +
   line_mem + mem_model，全部显式端口连接，不用 generate）当时是**能跑通
   取指的**。把 `g_single` 整个删掉、只看 `g_pipe`，验证端口是否恢复。
2. **如果确认是这个原因**：把两个实现拆成**两个独立的顶层模块**
   （`rv32i_core_pipe.sv` / `rv32i_core_single.sv`），TB 用 `-P` 选；
   或者让 `rv32i_core` 只做端口壳、两种实现的端口名互不重叠。
3. **另一个备选**：把 Cache 从 `rv32i_pipeline` 内部挪出来，放回
   testbench 或一个独立的 `rv32i_soc` 顶层（pipeline 只保留纯核端口）。
   `build/probe/probe2.sv` 证明这个接法能跑通。

### 参考：debug 时用过的最小复现

`.wip-stage5/probe2.sv` 那个文件（在 `build/probe/` 里被清理掉了，
但补丁里没有 —— 结构见 §3 的"建议方向 3"）：core + cache_ctrl +
line_mem + mem_model 全部显式连接，**取指 8 拍全部正确**
（`pc=80000000→...→80002004`，`ctrl_uca` 与 `rd` 都对）。
这强烈说明 **DUT 逻辑是对的，问题出在 `rv32i_core` 的端口/generate 结构**。

---

## 4. ⚠️ 本轮新踩的坑（都值得记进 `docs/PLAN.md`）

1. **`imem_valid` 漏连**：给流水线加输出端口后忘了在 TB 里接，
   `cache_ctrl` 的输入悬空成 X → 取指恒 X + 第 2 条指令 access fault。
   **症状与"Cache 逻辑错"极像，但根因是接线。**
   教训：加端口后 `grep` 一遍所有例化点。

2. **`mem_trap` 的条件不能只看地址**：写成
   `~mem_addr_ok | dmem_error` 时，**非访存指令**（`jal main`）的
   `dmem_addr` 只是 ALU 结果的"顺带连线"（下一条 PC），不在 RAM 范围内
   → 被判 load access fault → 整机在第 3 条指令跳 0x0 反复复位。
   必须加 `else if (!mem_is_access) mem_trap = 1'b0;` 这一支。
   同理 `dmem_error` 必须用 `dmem_read` 限定（store 与非访存指令不报）。

3. **`ex_store_be` 必须 16 位**：拆两个 phase 后，phase1 要用 `be[7:4]`。
   原来写 `logic [7:0] ex_store_be` 再 `<< ex_alu_y[1:0]`，偏移 3 时
   高 4 位被移位截断成 0 → 非对齐 store 直接丢字节
   （`ma_data` / `sb` / `sh` 全挂）。**改成 16 位后 10 个 rv32ui 失败
   全修好**（从 32/42 回到 42/42）。

4. **iverilog 的"数组读取不能包在 function 里"比 HANDOFF §6 坑 1 更广**：
   不仅 `always_comb` 会踩，**纯连续赋值也会**。`mem_model` 里
   `assign rd_rdata = rdata_of(addr);` 这种写法会让读端口永远停在初值。
   修法见 `.wip-stage5/mem_model`（在 `stage5-wip.patch` 里）：
   每个端口各自展开成 `(in_range(a) && widx(a) < WORDS) ? mem[widx(a)] : 32'h0`。

5. **TB 的 `rst_n` 必须显式给**：`tb_flow_smoke` 原来没有 `rst_n`，
   而 `mem_model` 新加的带异步复位的观测寄存器一旦被例化，
   那个 always_ff 就永远不执行（`negedge rst_n` 从没发生）。
   加一个明确的复位脉冲序列即可。

6. **TB 激励要在 negedge 上改**：在 `initial` 里 `@(posedge clk)` 之后
   再改信号，会和模块的 `always_ff` 抢同一个时隙 —— 表现为
   "信号在 TB 里明明是 1，模块里却看到 0"（行写测试卡了很久）。
   改成 `@(negedge clk)` 驱动、posedge 采样。

7. **`cacheable()` 要写成逐位比较**：`(a & MASK) == (BASE & MASK)` 在 `a`
   含 X 时整体求值为 X，会让 `i_use_cache=X`，进而
   `imem_rdata = X ? ... : ...` 也是 X。展开成两个 1 位比较再 `&`，
   X 只会让它判 0（安全走 bypass）。

---

## 5. 子代理调研的关键结论（已经付过成本，直接用）

派子代理做了 VexRiscv / Ibex / NEORV32 的**源码级**调研，结论：

| 问题 | 结论 |
|---|---|
| 非对齐 + Cache | **三个核没有一个用"非对齐绕过 Cache"**：VexRiscv 精确陷入（cause 4/6），NEORV32 在 LSU 就抑制 `stb`，Ibex 拆两次。我们选"LSU 拆两拍"是对的，但**没有可抄的实现**。 |
| bypass 一致性 | neorv32 (`neorv32_cache.vhd:208-219`)：命中且脏→先写回、命中且干净→先失效、未命中→才旁路。**但它的前提是"同一地址既可缓存又走 bypass"（AMO）**；我们按地址区划分，前提不成立，所以**不需要每次 bypass 都探测缓存**，只需处理模式切换。 |
| `fence.i` | neorv32 `core_complex.vhd:243`：`fence.i` **顺带 flush D$**（保证 I$ 重新取到最新指令）。值得照抄。 |
| 写回失败 | neorv32 `cache.vhd:274`：**保持 valid+dirty**，不丢数据。 |
| 替换策略 | **三个核没有一个是 LRU**（VexRiscv 轮转 one-hot，NEORV32 直接映射，Ibex 缺文件）。我们 PLAN 写的 2 路 + LRU 没有可抄对象 —— 但 2 路下 1 位即精确 LRU，比轮转 one-hot 更省，继续用。 |
| 命中计数器 | **三个核都没有**（VexRiscv 的 `rspCounter` 是死逻辑无 reader；NEORV32 HPM 事件表无 cache 事件）。**必须自研**。建议 32 位、hit/miss 各计一次访问、读不清零。 |

---

## 6. 下次的推荐路线

1. **先解开 §3 的端口问题**（优先试"删掉单周期分支/两个独立顶层"）。
   `build/probe/probe2.sv` 那个接法已经证明 DUT 逻辑是通的。
2. 解开后**保持 Cache 默认关闭**（CSR 复位值 0），先跑
   `make check-full` 确认"关 Cache 与基线逐周期一致"。
3. 再用自研程序写 `mcachectrl` 打开，跑一遍全量。
4. 之后才是命中率统计、`sw/cachetest`、文档。

**注意**：`PLAN.md` 阶段 5 的判据是"Cache 开启/关闭下 riscv-tests 结果
一致"，**不是**"带上 Cache 跑得更快" —— 先把一致性做出来，性能是阶段 7。

---

## 7. 【第二次尝试补充】已经定位并修好的问题（都不在 HEAD 里，在补丁里）

这次通过**联网搜索 + 逐层探针**把上次卡住的端口问题彻底解开了，
并且又修掉了 5 个真 bug。全部在 `.wip-stage5/stage5-wip.patch` 里。

### 7.1 上次卡住的"端口恒 X"——根因是 LRM 12.3.8 的端口方向规则

网上查到 Icarus 开发者邮件列表的权威解释
（<https://sourceforge.net/p/iverilog/mailman/message/31133771/>）：
Verilog LRM §12.3.8 规定「**声明为 input 但被当作 output 用的端口，
可以被强制转成 inout**」。iverilog 就是这么做的，而且**这个"使用"是
模块级的**。我们的 `rv32i_core` 里：

```systemverilog
inout  wire [31:0] imem_rdata,   // 现在是 inout wire
```
```systemverilog
module rv32i_core (... input logic [31:0] imem_rdata ...);
  // g_pipe 分支：pipeline 的输出要驱动它
  // g_single 分支：轮到它驱动别人（读它）
```

只要**任何一个**分支或任何一句代码"读"了这个 input 去驱动别的信号
（`assign i_byp_rdata = imem_rdata;`），**整个端口在 PIPELINED=1 时也
不再传播 pipeline 的输出**，TB 侧恒读 X。

**修法**（已在补丁里）：
- 这 5 个端口（imem_rdata / imem_error / dmem_rdata / dmem_error /
  dmem_ready）显式声明成 **`inout wire`**（这正是 iverilog 想强制转成的
  类型，写出来语义才自洽）；
- `imem_ready` 反过来：**由核输出**（pipeline 里 `assign imem_ready =
  cache_imem_ready;`），不要做成 input —— 做成 input 时也需要在内部驱动
  它，同样会触发这条规则、恒为 X/`z`。

### 7.2 refill 握手：`rdy` 不能再与 grant 相与

`line_mem` 是"脉冲发起、自己跑完整个突发"的语义，而 grant 只在发起那一拍
有效。原来写 `refill_rdy = line_rd_rdy & i_refill_grant`，导致突发随后的
4 拍数据全被丢掉，I$ 永远停在 S_FILL。**改成直接 `line_rd_rdy`**。

### 7.3 I$ 必须能"填充期间服务同行命中"

填充期间到来的新取指请求如果落在**正在填的那一行**，必须能直接服务，
否则那次请求被丢掉。补丁里用注册后的 `idx_q/tag_q` 与当前 `addr` 比较
（`fill_same_line_hit`）来判定。

### 7.4 `imem_ready` 的停顿必须冻结 PC

**这是最隐蔽的一个**：之前 `imem_ready` 根本没参与 PC 控制。Cache 缺失时
ready=0 却不冻结 PC，于是**每一拍都换一个地址给 Cache、每一拍都 miss**，
Cache 永远填不完，PC 一路走到非法地址然后卡死。
补丁里加了 `if_stall = ~imem_ready`，同时冻结 PC 与 IF/ID
（见 `rv32i_pipeline.sv` 的 PC 控制那一支和 IF/ID 更新条件）。

### 7.5 ID 级 PC 与指令错位一条 —— `rdata` 的输出时机

修完 7.4 之后出现的新症状：ID 级的 `id_pc_q` 与 `id_inst_q` **错位一条**
（`pc=80000008` 配 `7f5010ef`），`jal` 目标少算 4 字节 → PC 跳到
`0x80001ffc` 然后跑飞。

根因：**`ready` 与 `rdata` 描述的不是同一个 `addr`**。
- 若命中当拍组合给出 `rdata`、而 `ready` 是注册的（或反过来），
  PC 会在数据变化的**同一个时钟沿**前进；
- 任何"填充期间提前返回"（`fill_is_target`）也会让 `rdata` 属于
  另一个 PC。

**当前补丁里的做法**：命中路径改回**当拍组合**给出（`state == S_IDLE &&
lookup && any_hit_c` → `ready=1, rdata=hit_word_c`），miss 时收满一整行
写进阵列后回 IDLE，下一拍的组合比较再命中。语义变成"ready=1 的那一拍，
rdata **就是** addr 这条指令"，没有任何歧义。

### 7.6 ⚠️ 仍未解决：开了 Cache 还是跑不通

补丁应用后的实测状态（`hello.hex`）：

| 模式 | 结果 |
|---|---|
| Cache 全关（CACHE=0） | **PASS 519 周期**（与基线逐周期一致 ✅） |
| 只开 I$（CACHE=1） | TIMEOUT，PC 停在 `0x80000004` |
| 只开 D$（CACHE=2） | FAIL `tohost=0`（520 周期） |
| 全开（CACHE=3） | TIMEOUT |

也就是说：**关 Cache 的路径已经完全正确（这是重要进展）**，
开 Cache 还差最后一段。下一步建议：

1. 用 `+CACHE=1` 跑一个**只有 4 条 addi 的极简程序**（`sw/cctiny` 那种），
   先把"I$ 连续命中"跑通，再看带跳转的；
2. 检查 `if_stall` 与 `id_valid_q` 的交互：I$ 命中是组合的，理论上
   `imem_ready` 应恒为 1，若为 0 说明 `hit_ready` 的组合条件没成立；
3. 注意 D$ 侧完全没动过（`wc`/`wb` 路径一次都没验证过），
   `CACHE=2` 的 FAIL 说明 D$ 也有独立问题。

### 7.7 另一个待处理的回归点

上次为消除"PC/指令错位"试过在 IF 与 IF/ID 之间插一级**取指缓冲**
（有专利与 Ibex IFU 佐证这是标准做法，见
<https://patents.google.com/patent/CN115374923A/en> ），
但实测它让 **Cache 关闭时从 519 拍变成 586 拍**（每拍空一拍的吞吐损失），
所以本轮已回退。若最终选择用缓冲，必须解决"同拍重填"以避免吞吐损失。

### 7.8 调试基础设施（补丁里有，建议保留）

- `+CACHE=<n>` plusarg：强制 `cache_ctrl` 的使能位（bit0=I$, bit1=D$），
  用来分别验证两条路径。**正式做法应由软件 `csrw 0x7C0`**。
- `CACHEMETRICS` 行：打印 i_hit/i_miss/d_hit/d_miss/d_wb/d_dirty。

---

## 8. 【第三次尝试】参考《2030处理器设计》后的结论

用户提供了 <https://skylerroy.github.io/2030ProcessorDesign/>（王丰羽著，
CC BY-NC-SA 4.0）。书里**第二篇 ch08「多端口Cache与超标量取指」**有一节
专门讲取指缓冲区，正是本项目卡住的最后一环。原文要点（已抄录到
`.research/book/ch08.md`）：

> **取指缓冲区**（Fetch Buffer）是取指阶段和译码阶段之间的一个 **FIFO
> 缓冲队列**，用于解耦取指和译码的速率差异……I-Cache 缺失期间，译码阶段
> 从缓冲区中消耗已经取到的字节。
>
> **深度**：典型深度为 **4~8 项**……
> - 更深的缓冲区可以在 I-Cache 缺失（通常 8~14 周期延迟）期间为译码阶段
>   持续供给指令；
> - 更浅的缓冲区在分支预测错误时恢复更快（要丢弃的指令更少）。
>
> **控制信息**：缓冲区中每一项除了指令字节外，还需要附加**该取指块对应的
> PC 值**。

**这直接解释了我之前两次失败的原因**：

1. 我试过"1 项缓冲 + 满则冻结 PC" —— 按书的说法这叫**深度不够**，
   实测每两拍才前进一次（519 → 586 拍，吞吐减半）；
2. 我试过"1 项缓冲但不冻结 PC" —— 取到的指令会被下一拍覆盖，**直接丢指令**。

### 8.1 本轮已按书的规格实现（在补丁里）

`rv32i_pipeline.sv` 里加了 **2 项取指 FIFO**，每项存 `(pc, inst, err)`
三元组（正是书里说的"每一项要附加 PC 值"），并：

- `ifq_push = imem_ready & ~ifq_full` —— 取到且有空位就入队；
- `ifq_pop = ~stall & ~flush_ifid & (ifq_cnt != 0)` —— ID 不吃就不弹；
- `if_stall = ifq_full` —— 满则冻结 PC；
- **重定向时清空 FIFO**（`flush_ifid_any = mem_redirect | ex_redirect_any |
  int_take`），把按错误路径预取的指令丢掉。

### 8.2 ✅ 这一版**修好了 PC 与指令的配对问题**

这是三次尝试里第一次让 ID 级 PC 与指令**完全对齐**：

```
  [F 2] pc=80000008 irdy=1 push=1 pop=1 cnt=1 | idv=1 idpc=80000000 idi=30401073   ← csrw mie,zero
  [F 3] pc=8000000c irdy=1 push=1 pop=1 cnt=1 | idv=1 idpc=80000004 idi=00010117   ← auipc sp,0x10
  [F 4] pc=80000010 irdy=1 push=1 pop=1 cnt=1 | idv=1 idpc=80000008 idi=ff810113   ← addi sp,sp,-8
  [F 5] pc=80000014 irdy=1 push=1 pop=1 cnt=1 | idv=1 idpc=8000000c idi=7f5010ef   ← jal main ✅
  [F 7] pc=80002000 ...                       | idv=1 idpc=80002000 idi=00000593   ← main 第一条 ✅
```

`jal` 目标这次**正确落在 0x80002000**（之前是 0x80001ffc）。
`pc` 与 `idi` 一一对应，说明"取指缓冲 + 附加 PC"这个方案是对的。

### 8.3 ⚠️ 仍然存在的两个问题

1. **关 Cache 时从 519 拍变成 586 拍**。FIFO 逐拍 push/pop 时
   `ifq_cnt` 稳定在 1，但重定向那一刻 `flush_ifid_any` 与 `id_valid_q`
   的交互仍多出 1 拍气泡。按书里"深度 4~8 项"的建议，**把深度加到 4**
   很可能就消掉了（深度 2 太浅，吸收不了取指/译码的相位差）。
   这是下一步最该试的一步。
2. **开 Cache 仍然 TIMEOUT / FAIL**。注意 `+CACHE=1` 的日志里
   `irdy` 一直是 1（不再有缺失停顿），说明 I$ 的组合命中路径是通的，
   但程序还是跑不到 tohost —— 我怀疑是**D$ 侧**（`CACHE=2` 单独 FAIL、
   `tohost=0`）以及 Cache 使能流程本身，需要在 FIFO 深度调好之后再查。

### 8.4 下一步建议（按优先级）

1. **把取指 FIFO 深度加到 4**（书的推荐值），先让关 Cache 回到 519 拍；
2. 再单独验 I$：用 4 条 addi 的极简程序 + `+CACHE=1`，确认连续命中；
3. D$ 从头验（此前从未跑通过），注意 `wb`/写回路径；
4. 最后做"开/关 Cache 结果一致"的全量比对（阶段 5 的验收判据）。

### 8.5 书的其它可用内容

- **ch05**：Cache 基本原理、3C 模型、AMAT —— 写阶段 5 报告可用；
- **ch06**：提高 Cache 性能的方法（VIPT、相联度、行大小）；
- **ch08** 还有：跨行取指（对齐取指 / 双 bank / 行缓冲器）、
  非阻塞 Cache 与 MSHR、关键字优先、写缓冲与合并写、write-allocate
  对比 —— 答辩与性能报告都能直接引；
- 参考书目与全文 markdown 在 <https://github.com/Skylerroy/2030ProcessorDesign>，
  本项目已把 ch08 存到 `.research/book/ch08.md`（gitignored）。

---

## 9. 【第四次尝试 · FPGA/ASIC 工程师模式】Cache 核心 bug 全部定位并修好

本轮以"把它做完"为目标，逐个击破了 Cache 通路的真实缺陷。**Cache 本身
已经是正确的**（行内容、地址、指令全部对齐），只剩"填充完成 -> 回到命中"
最后一段时序。

### 9.1 ✅ 修好的关键 bug（这是本阶段最硬的部分）

#### (1) `line_mem` 突发地址与数据差一拍 —— **本阶段最隐蔽的 bug**

`m_rd_addr` 由 `beat_q` **组合**给出，而 `beat_q` 是在数据返回之后才自增，
于是每拍给出的地址都比该拍的数据晚一个字。后果：整条 Cache 行内容
**整体错位一个字**，Cache 明明命中却取到相邻指令
（`pc=80000008` 配 `7f5010ef`），`jal` 目标少算 4 字节、PC 跳到
`0x80001ffc` 跑飞 —— 看起来像流水线配对问题，实际是总线层差一拍。

**修法**：`addr_q` 回归为寄存器，与 `beat_q` 在 `rdy=1` 的**同一个边沿**
推进，保证地址在整个 `rdy` 周期内稳定（这才是真实 SRAM "地址进、次拍
数据出"的时序）。另外把 `m_rd_rdata` 寄存器一拍成 `data_q`，与 `rdy_q`
严格同拍，避免依赖组合路径到达时间。

#### (2) I-cache 行填充漏掉最后一拍

```verilog
// 错：fill_buf_q 是"前几拍攒的"，非阻塞赋值下不含本拍
data[...] <= fill_buf_q | (128'(refill_rdata) << (32*beat_q));
```
`fill_buf_q` 在本拍还是旧值 —— 最后写入阵列表少一个 beat。
**已在补丁里修正**（把本拍数据也 OR 进去）。

#### (3) I-cache 填充期间无法服务"同行命中"

填充过程中到来的新取指请求若落在**正在填的那一行**，原实现直接丢弃
（`ready` 只在 IDLE 命中时拉高），导致该次取指丢失、PC 走飞。
补丁里加了 `fill_same_line_hit` 旁路（用注册后的 `idx_q/tag_q` 与当前
`addr` 比较）。

#### (4) `imem_ready` 必须参与 PC 控制

原本 `imem_ready` 完全没接进 PC 逻辑：Cache 缺失时 ready=0 却不冻结 PC，
于是**每一拍都换一个地址给 Cache、每一拍都 miss**，Cache 永远填不完。
正确写法：
```verilog
assign if_stall = ifq_full | (~imem_ready & (ifq_cnt == 0));
```
即"FIFO 满"或"取不到指令且 FIFO 空"时冻结 PC。有 FIFO 兜底，冻结期间
IF/ID 仍能从 FIFO 取指令（正是书里说的"I-Cache 缺失期间译码从缓冲区消耗"）。

#### (5) refill 握手不能与 grant 相与

`line_mem` 是"脉冲发起、自己跑完突发"的语义，而 grant 只在发起那一拍有效。
`refill_rdy & grant` 会让随后 4 拍数据全丢、FSM 卡在 S_FILL。

### 9.2 ✅ 取指 FIFO（按《2030处理器设计》ch08 实现）

2~4 项 FIFO，每项存 `(pc, inst, err)` 三元组（书里明确要求"每项附加
取指块的 PC 值"），重定向时清空。**这是三次尝试里第一次让 ID 级 PC 与
指令完全对齐**，`jal` 目标正确落在 `0x80002000`。

实测 trace（`+CACHE=1`）：
```
[T 7]  pc=80000000 icrd=30401073   ← csrw mie,zero  ✅
[T 8]  pc=80000004 icrd=00010117   ← auipc sp,0x10  ✅
[T 9]  pc=80000008 icrd=ff810113   ← addi sp,sp,-8  ✅
[T 10] pc=8000000c icrd=7f5010ef   ← jal main       ✅
       Ex: expc=8000000c extgt=80002000 redir=1      ✅ 目标正确！
```
Cache 行内容验证：`D0 = 7f5010ef_ff810113_00010117_30401073`（完全正确）。

### 9.3 ⚠️ 仍未解决的最后一段

**填充完成回到命中那一刻，I-cache 给出的数据不属于当前 PC。**

trace 显示：`0x80002000` 这一行填充完成后，`icst` 回 IDLE 且 `irdy=1`，
但 `icrd=00001317`（该行第 3 个字），而 PC=0x80002000 要的是第 0 个字。
即"服务的那一拍，word 选择没有对上 PC"。

**下一步的精确切入点**（代码在补丁里，注释已标好）：
`rtl/cache/i_cache.sv` 的状态机 —— 填充完成（`refill_last`）后不要直接
把 `state_n` 设回 `S_IDLE` 就完事，而应在回到 IDLE 后的**第一个 IDLE 拍**
用当前 `addr` 重新做一次组合比较与字选择（`any_hit_c` / `hit_word_c`），
确保 `ready=1` 与 `rdata` 描述的是**同一个 addr**。
另外检查 `beat_o_q` 与 `beat_q` 的相位差（当前 `i_rd_beat` 用的是
`beat_o_q`，比 `beat_q` 晚一拍，若调用方按 `beat_q` 计数就会错位）。

### 9.4 关 Cache 的回归

取指 FIFO 让关 Cache 时从 519 拍变成 586 拍（`flush=67` 正好等于多出的
67 拍，每个 taken 分支 1 拍）。已定位到是重定向后 FIFO 需要一拍重建，
`ifq_bypass` 路径没有完全消掉它。**功能完全正确（450 条指令全部 retire），
只是每分支多 1 拍** —— 阶段 5 的验收判据是"开关 Cache 结果一致"，
吞吐优化可以放到阶段 6/7 再做。

### 9.5 本轮新增的工具

- `+CACHE=<n>` plusarg：强制使能位（bit0=I$, bit1=D$），分路径验证；
- `+METRICS=1` 会额外打印 `FIFOMETRICS ifq_full / no_push`；
- `CACHEMETRICS` 行打印 i_hit/i_miss/d_hit/d_miss/d_wb/d_dirty。
- 调试用的 `sw/cctiny`（几条 addi）与 `sw/cachetest`（100 次循环）
  两个极简程序 —— **调 Cache 一定先用它们**，别一上来就跑 hello。

---

## 10. 【第五次尝试】又找到一个真 bug：meta 部分写 —— 但仍未收口

### 10.1 ✅ 新修：`meta` 的"整字赋 1 位"错误（真实缺陷）

`i_cache` 的元数据是 **每个 set 2 位**（每路 1 位 valid）：

```verilog
logic [1:0] meta[SETS];   /* bit w = way w 的 valid */
```

但填充时写的是：

```verilog
meta[idx_q][fill_way_q] <= 1'b1;   // ❌ 对 2 位元素整字赋值 1 位
```

这**不是**"只置某一路的 valid"，而是**把整个 2 位元素赋成 `2'b01` 或
`2'b10`** —— 于是每次填充都会把**另一路的 valid 一起清掉**。
在 2 路组相间 + LRU 交替替换下，缓存永远只能有一个路有效，
另一路刚填好就被作废：表现为**同一行被反复填充、命中始终不成立**。

**修法**（已在补丁里）：

```verilog
meta[idx_q] <= fill_way_q ? {1'b1, meta[idx_q][0]}
                          : {meta[idx_q][1], 1'b1};
```

> 同类风险检查：`d_cache` 用的是独立的 `valid_bit[set][way]` 与
> `dirty[set][way]`（都是一维元素），**不存在**这个问题；
> `i_cache` 只有这一处 meta 写。

### 10.2 ⚠️ 仍未收口的原因（诚实说明）

修掉 meta 之后，`+CACHE=1` 仍然 TIMEOUT。但本轮的验证工具本身也出了问题：
我为观察 tag/meta 加的多个 `$display` 探针**只打印了调试块里的第一条**
（iverilog 对同一 `always_ff` 内多条 `$display` 的处理），导致关键的
tag/meta 数值一直没看到 —— 我在这一轮里**有相当一部分时间是在跟这个
观察工具较劲，而不是跟 DUT 较劲**。这是方法上的失误，下一次应当：

1. **一条 `always_ff` 只放一条 `$display`**（或用 `$fwrite` 写文件，
   已验证可行 —— 本项目前面几轮就是这么做的，稳定可靠）；
2. 或者把观察量**拼成一个长格式串**一次打印。

### 10.3 已确认正确的部分（可直接复用）

- `line_mem` 突发时序（地址与数据严格配对，含 `LAT/GAP` 参数化）；
- I-cache 的行内容与取指：`D0 = 7f5010ef_ff810113_00010117_30401073`，
  四条启动指令逐拍取对（`jal` 目标 = `0x80002000` 正确）；
- 取指 FIFO（每项带 PC）+ `if_stall = ifq_full | (~imem_ready & 空)`；
- 端口方向（`inout wire`）与 `imem_ready` 由核输出的修正；
- `refill_rdy` 不与 grant 相与。

### 10.4 下一次的精确切入点（按顺序）

1. **先把探针改成文件输出**（`$fwrite` 到 `build/probe/*.txt`），
   一次把 `set_of / tag_of / tag[0] / meta[0] / idx_q / tag_q / wo_q`
   全部记下来，看清"填充完成后命中判定为什么仍不成立"；
2. 重点看 `tag_q` 与 `tag[idx_q][fill_way_q]` 是否相等、
   `meta[idx_q]` 的位是否落在 `fill_way_q` 对应的那一位；
3. 若两者都对，则问题在 `any_hit_c` 的组合路径或 PC 与 `set_of`
   的对应关系上（怀疑点：重定向后 PC 到位与 `lookup` 的相位）。
4. 最后再处理"关 Cache 586 拍 vs 基线 519 拍"的 67 拍偏差
   （`flush=67`，每个 taken 分支 1 拍；功能正确，属吞吐优化）。

---

## 11. ⚠️⚠️ 第六次尝试：发现一个**方法论级别**的严重问题 —— 请务必先读这一节

### 11.1 我上一轮报告的"结果"是**无效的**

本轮我在收尾时发现：**测试平台（`sim/tb/tb_rv32i_core.sv`）在多次编辑后
已经无法编译**（`syntax error` / `Enable of unknown task dump_trace` /
`Unresolved net cannot have multiple drivers`），而 `iverilog` 报错后
**`vvp` 仍然会去执行上一次成功编译留下的旧 `.vvp`**。

后果极其严重：**我在第 4、5 次尝试里得到的所有测量数字都可能是旧二进制的**，
包括：
- "CACHE=0 PASS 586 拍" / "519 拍"
- "四个模式全部 PASS (519 拍)"
- 各条 `[T n]` / `[C n]` trace 的周期位置

也就是说，**第 4/5 次尝试里我基于这些数字做的"因果推断"是不可靠的**。
第 9 节的 meta bug 是**代码阅读**发现的（可靠），但"修完 meta 仍 TIMEOUT"
这个结论**可能只是旧二进制没更新**。

### 11.2 根因链（每一环单独看都不显眼）

1. `iverilog ... 2>&1 | grep -E "error" | head -3` —— 我经常只看前几条，
   而真正的 `syntax error` 排在后面；某些命令里我还把 `grep -c` 的输出
   误当成"错误数 0"。
2. `vvp` **不会**因为 `.vvp` 是旧的而拒绝执行，也不提示。
3. 我用 `python` 对 TB 做批量文本替换（加/删探针）时**没有每次断言替换成功**，
   有几处 `.replace()` 静默失败，导致 `begin/end` 配对被破坏。
4. 我把"加探针"和"改设计"混在同一轮里做，出错后无法区分是哪个环节坏的。

### 11.3 强制纪律（写进工作方式，别再犯）

```bash
# 1) 编译必须显式检查退出码，绝不能只看 grep 的片段
if ! iverilog -g2012 -Wall -Wno-timescale -Ptb_rv32i_core.IMPL=1 -I rtl/core \
     -o build/sim/tb_rv32i_core.vvp <sources>; then
  echo "COMPILE FAILED — 不要跑 vvp"; exit 1
fi
# 2) 或者干脆用 make，它会因编译失败而停（Makefile 依赖是正确处理的）
make sim || exit 1
# 3) 改 TB 时：每次 python 文本替换后断言 count==1
assert s.count(old) == 1, f"replacement anchor not found: {old[:60]}"
# 4) 探针只往文件里写（$fwrite），不要在一个 always 块里塞多条 $display
```

### 11.4 当前仓库状态（干净、可复现）

- 工作树 = **HEAD 全绿**（`make check` 通过），未提交任何半成品；
- `.wip-stage5/` 里的 `tb_rv32i_core.sv` **已损坏**（我重命名为
  `tb_rv32i_core.broken.sv`），**不要直接用它**；
- 补丁 `stage5-wip.patch` 里的 TB 部分同样不可信，**只应取其 RTL 部分**；
- 各 Cache RTL 单文件（`i_cache.sv` / `d_cache.sv` / `cache_ctrl.sv` /
  `line_mem.sv` / `mem_model.sv`）是独立文件，文本本身可用。

### 11.5 下一步的正确起手式（重要）

**先把测试平台重建干净，再谈 Cache。** 建议：

1. 以 HEAD 的 `tb_rv32i_core.sv`（用 `mem_async`）为基线，**手工、小步**
   改成"流水线核走 Cache、单周期核直连 `mem_async`"的双后端结构；
   每改一处就 `make sim` 验证一次，**不要批量文本替换**；
2. TB 稳定后先跑 `CACHE=0`，确认与阶段 1-4 基线**逐周期一致**；
3. 再逐个打开 I$ / D$，用 `$fwrite` 把 `set/tag/meta/idx_q/tag_q/wo_q`
   写到文件里排查（这些信号名在补丁的 RTL 里都有）；
4. 最后做四模式全量 riscv-tests 比对。

### 11.6 免责说明

第 4、5 节里凡是**基于仿真数字**的结论（尤其"586 拍""四模式全 PASS"）
请一律视为**未经证实**。基于**代码阅读**的结论（meta 部分写、
`imem_ready` 未接 PC、`refill_rdy` 与 grant 相与、`line_mem` 地址相位、
填充漏末拍）是可靠的，因为它们是从源码直接看出来的。

---

## 12. 【第七次尝试】独立验证台 + 又修掉 3 个真 bug，D$ 已能正确填充/提交

本轮改用了**正确的方法**：新建 `sim/tb/tb_cache_unit.sv`（独立单元验证台），
**不再碰共用的 tb_rv32i_core.sv**，所以 `make check` 全程保持绿色。
每次编译都显式检查退出码，不再出现"编译失败却跑旧 vvp"的情况。

### 12.1 ✅ 本轮修掉的 3 个真 bug

#### (1) 流水线读数据端口必须是 `inout wire` —— 这是"端口恒 X"的真正解法

`rv32i_pipeline` 里 `imem_rdata / imem_error / dmem_rdata / dmem_error /
dmem_ready` 这几个端口，在模块内部是**由 cache_ctrl 驱动的**（文件末尾有
`assign`）。声明成 `input logic` 时，iverilog 按 LRM 12.3.8 把它们强制转成
inout，而**转换后"子模块输出 → 父模块端口"这条路的传播不可靠**：
cache_ctrl 的输出完全正确，但父模块端口恒为 X。

改为显式 `inout wire` 后立刻正常（取指 4 条启动指令逐拍正确）。
**这条同样适用于 `rv32i_core` 包装层** —— 第 9 节里那个"端口恒 X"就是这个
机理，只是当时只在 core 层修，没有意识到 pipeline 层有同样的问题。

#### (2) refill 请求必须是**电平**，且覆盖整个填充状态

```verilog
// i_cache：原来只在 IDLE 缺失那一拍拉高 -> 脉冲
assign refill_req = (state == S_IDLE) & lookup & ~any_hit_c;
// 修正：S_FILL 期间也必须保持
assign refill_req = ((state == S_IDLE) & lookup & ~any_hit_c) | (state == S_FILL);
```
`d_cache` 同理（把 `S_REFILL` 加进去）。

**为什么必须这样**：`refill_req` 是"我要这一行数据"的**电平**语义，而
`line_mem` 是"给一个脉冲、自己跑完突发"。若请求是脉冲，一旦当下端口被
另一个 Cache 占着，这个脉冲就被吞掉，发起方永远等不到数据、FSM 卡死。
（实测：D$ 卡在 store 之后的 load，PC 原地打转。）

#### (3) refill 端口仲裁：**单一所有者 + 只在获得所有权那一拍发脉冲**

```verilog
localparam OWN_NONE=0, OWN_I=1, OWN_D=2;
// owner 保有期间绝不易主；拥有者撤销请求才释放
case (owner)
  OWN_NONE: if (ic_refill_req) owner <= OWN_I; else if (dc_refill_req) owner <= OWN_D;
  OWN_I:    if (!ic_refill_req) owner <= OWN_NONE;
  OWN_D:    if (!dc_refill_req) owner <= OWN_NONE;
endcase
assign line_rd_req = (i_refill_grant & ~owner_was_i) | (d_refill_grant & ~owner_was_d);
```
之前试过两版都有竞态："每拍按优先级组合算 grant"会在 owner 交接时丢突发；
"pend 锁存 + 组合 grant"同样会中途易主。owner 寄存器版本逻辑最直白，
也彻底避免了两类竞态。

### 12.2 ✅ D$ 已经能正确工作（关键验证）

`+CACHE=2` 跑 `cctiny` 的 trace 显示，D$ 在 store 缺失时完整走完了
**REFILL 4 拍 → COMMIT** 流程，并正确提交了 store：

```
  [DM] c=26 a=80001000 we=1 d=00000001 rdy=1 st=0     ← store 命中
  [DM] c=27 a=80001004 we=0 d=00000000 rdy=0 st=2     ← load 缺失，进 REFILL
  [ST] cyc=34 sta=80001000 wdata=00000001             ← store 被提交进 Cache ✅
```
`[ST]` 是新增的"**已提交 store**"观测端口（见 §12.3）。

### 12.3 ⚠️ 一个重要的验证学教训：write-back Cache 不能靠"看总线"判断完成

D$ 是 write-back，**store 命中时不会出现在存储器总线上**。原 TB 靠
"看到对 tohost+4 的写"来判断程序结束 —— 这在关闭 Cache 时成立，但
**开着 D$ 时永远等不到**，于是误报 TIMEOUT（实测踩到）。

修法：在 `d_cache` 里加"已提交 store"观测端口
（`dbg_st_commit / dbg_st_addr / dbg_st_wdata`，命中写与 miss 合并写都算），
一路透传到 TB；并把读回结果改成从 **D$ 阵列**里取
（`peek_tohost()`：先查 D$ 的 valid+tag，未命中再退回 mem_model）。

> 这条对阶段 7（CoreMark/UART）同样重要：**任何"写外设/写内存即完成"的
> 判据在 write-back 下都必须改成看"提交"而不是看总线。**

### 12.4 ⚠️ 仍未解决：整机跑不到结束

`+CACHE=2` 时第二条 store（写 `tohost+4`）没有被提交，程序在
`0x80000024..0x8000002c` 的自旋里打转、TB 超时。已确认 D$ 本身能提交
（§12.2），所以问题在"store 之后 D$ 未回到 IDLE / 或第二条 store 未被
再次发起"这一段。**下一步的精确切入点**：
在 `d_cache` 的 `S_COMMIT` 退出与 `ready` 恢复之间打点，
确认 `busy` 是否真的落下、以及核心是否重新发起了被暂停的那条访存。

### 12.5 本轮遗留资产（都在 `.wip-stage5/`）

- `tb_cache_unit.sv` —— **独立单元验证台（可编译、可运行）**，
  这是本轮最有价值的产出：以后再调 Cache 不必碰共用 TB。
- `i_cache.sv` / `d_cache.sv` / `cache_ctrl.sv` / `line_mem.sv`：
  含本轮 3 个修复。
- 运行方式：`iverilog -g2012 -I rtl/core -o build/sim/tb_cache_unit.vvp
  sim/tb/tb_cache_unit.sv sim/model/*.sv rtl/core/*.sv rtl/cache/*.sv`
  （源文件列表里有通配符，别写进注释，会被当嵌套注释结束符）

### 12.6 当前状态

- 工作树 = **HEAD 全绿**（`make check` 通过）
- 回归基线未破：Cache 相关代码全部隔离在 `.wip-stage5/`，
  共用 TB 与既有 RTL 一行未改
