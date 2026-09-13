# Pangu100Pro-SoC 分阶段实施计划

> 目标：RV32I + Zicsr/Zifencei，5 级流水线（IF/ID/EX/MEM/WB），单发射、顺序执行，
> 2 路组相联 I/D Cache，BTB 动态分支预测，完整 M-mode 异常/中断。

## 0. 环境现状（已验证）

| 工具 | 版本 | 路径 | 状态 |
|---|---|---|---|
| riscv64-unknown-elf-gcc | 14.2.0 | `.tools/riscv/` | ✅ `-march=rv32i_zicsr_zifencei -mabi=ilp32` |
| Icarus Verilog | 12.0 | `.tools/sim/` | ✅ 可仿真（`-g2012`） |
| Verilator | 5.032 | `.tools/sim/` | ✅ `--cc --exe --build` 可跑 |
| python3 / make / g++ | 3.14 / 4.4 / 15.2 | 系统 | ✅ |

**约束**：`sudo` 被 `no_new_privileges` 禁止，系统级安装不可用；工具均以用户态
解包到工程内 `.tools/`（`.gitignore` 排除，不入库）。`/tmp` 在不同命令间不持久，
所有产物必须落在工程目录内。

**Spike**：apt 无包，需源码编译（依赖 autoconf/automake/libboost）。规划为
**可选增强**，放在阶段 8 尝试；主验证链不依赖它（见下）。

---

## 阶段划分与验收标准

每个阶段**必须验收通过后才进入下一阶段**，验收证据（仿真日志 + 波形）归档到
`test/` 与 `docs/waveforms/`。

### 阶段 0：环境与骨架（本次完成）
- 工具链解包、wrapper 脚本、Makefile、仿真流程贯通
- **验收**：`make toolcheck` 全绿；一段 RV32I 程序能编译成 `bin/hex`

### 阶段 1：单周期 RV32I 完整功能 ✅ 已完成
- 实现全部 RV32I 基础整数指令（含 LUI/AUIPC/JAL/JALR/BRANCH/LOAD/STORE/OP-IMM/OP）
- 实现 Zicsr 六条 + Zifencei，M-mode CSR：mstatus/mie/mip/mtvec/mepc/mcause/mtval/mscratch
- 异常：非法指令、ECALL、EBREAK、指令地址错位、访问 fault
- **验收**：`riscv-tests` 的 `rv32ui-p-*` 全部 PASS（该套件自带 golden 比对，是 ISA 正确性的权威判据）

**验收结果（实测）**：`make riscv-test` → **42 PASS / 0 FAIL**，证据见 `test/stage1-acceptance.txt`。

交付物：
| 文件 | 行数 | 说明 |
|---|---|---|
| `rtl/core/rv32i_defs.svh` | 116 | 公共定义（用 localparam 而非 package/enum，兼容 PDS ADS） |
| `rtl/core/decoder.sv` | 325 | 主译码器，纯组合，阶段 2 可原样搬到 ID 级 |
| `rtl/core/csr_file.sv` | 161 | M-mode CSR 组 + mcycle/minstret 计数器 |
| `rtl/core/rv32i_core.sv` | 368 | 单周期顶层 + 异常判定 |
| `rtl/core/alu.sv` / `imm_gen.sv` / `regfile.sv` | 118 | 叶子模块 |
| `sim/model/mem_async.sv` | 148 | 参考存储器（非对齐支持） |
| `sim/tb/tb_rv32i_core.sv` | 212 | 监控 tohost 判定 PASS/FAIL，失败时打印环形 trace + 寄存器堆 |
| `scripts/run_riscv_tests.sh` | 97 | 批量跑测试，从 ELF 符号表读 tohost 地址 |

**阶段 1 期间踩到的坑（都已修，记录备查）**：
1. R 型指令漏设 `opb_sel = OPB_RS2`，导致 `add` 变成 `rs1+0`（默认值是服务 I 型的 `OPB_IMM`）。
2. LB/LH 没按地址低位选字节通道，读 `0x...01` 拿到的还是 `0x...00` 的字节。
3. TB 硬编码 `tohost = 0x80001000`：`ld_st` 的 `.text.init` 有 0x103c 字节，把 `.tohost`
   挤到了 `0x80002000`。改为从 ELF 符号表读取。
4. **iverilog 不会因为函数内部读过的存储器数组被写入而重新触发连续赋值** ——
   读端口会永远停在镜像初值。修法：存储器数组的读取必须直接写在 `always_comb` 里，
   不能包在 function 内。这个坑极隐蔽，只有期望值与初值不同时才暴露。
5. 用字节数组做组合读会被 iverilog 展开成 8×65536 的 mux，编译卡死（>60s）。
   改用字数组 + 双字窗口移位（编译 0.008s）。

**非对齐访问的决策**：`rv32ui-p-ma_data` 要求非对齐可用，而 `rv32mi-p-ma_addr` 要求非对齐陷入 ——
两者看似矛盾。但 `ma_addr` 的注释明确写 *"either writes the correct value, or takes an
exception and performs no writeback"*，**两种行为都接受**。因此选择**硬件支持非对齐**，
两个套件可同时通过。参考存储器用双字窗口 + 8 位字节使能实现（见 `mem_async.sv` 注释中的
硬件实现提示：真实 Block RAM 需要在阶段 2 后决定"拆两次访问"还是"陷入由软件模拟"）。

### 阶段 2：5 级流水线化 ✅ 已完成
- IF/ID/EX/MEM/WB 五级寄存器，单发射顺序执行
- **验收**：阶段 1 同一套 riscv-tests 在流水线上全 PASS

### 阶段 3：冒险处理 ✅ 已完成
- EX/MEM→EX、MEM/WB→EX 数据前递；load-use stall；分支/跳转 flush
- **验收**：riscv-tests 全 PASS；波形确认 load-use stall 与分支 flush 各 1 例

**验收结果（实测）**：流水线 `rv32ui-p-*` **42 PASS / 0 FAIL**，单周期基线仍 42/42。
两者共用同一个 testbench 与同一套测试，靠 `-Ptb_rv32i_core.IMPL=0/1` 切换编译。

冒险事件计数（`+METRICS=1` 打开，比肉眼看波形更严格）：

| 测试 | load-use 停顿 | 冲刷 | 重定向 | retire |
|---|---|---|---|---|
| `rv32ui-p-ld_st` | 149 | 11 | 6 | 1002 |
| `rv32ui-p-ma_data` | 54 | 11 | 6 | 419 |
| `rv32ui-p-simple`（无 load） | **0** | 10 | 5 | 80 |

交付物：

| 文件 | 说明 |
|---|---|
| `rtl/core/rv32i_pipeline.sv` | 五级流水线主实现 |
| `rtl/core/rv32i_core.sv` | 顶层包装，`PIPELINED` 参数选择实现 |
| `rtl/core/rv32i_single.sv` | 阶段 1 的单周期基线（保留作黄金参考，AB 对比用） |
| `sim/tb/tb_rv32i_core.sv` | 共用 TB，`IMPL` 参数选择实现，含冒险计数与失败回溯 |

**流水线化期间踩到的坑（都已修，记录备查）**：

1. **MEM/WB 前递用了 `wb_alu_y_q`** —— 它只在 `wb_sel = WB_ALU` 时才等于写回值：
   load 时是地址、JAL 时是 ALU 结果而非 PC+4、CSR 读时也不对。
   必须用最终的 `wb_wdata`。
2. **EX/MEM 前递固定用 `mem_alu_y_q`** —— 同样要按 `wb_sel` 选（`mem_fwd_data`）。
   这个坑在 `lui` + `addi` 组合出来的 `li` 序列上才暴露。
3. **3 条指令距离的 RAW** —— 生产者已在 WB、消费者还在 ID 同一拍时，前递网络
   （只管 EX）够不着：寄存器堆是组合读 + 时钟写，消费者在周期 N 读到的是旧值，
   而写要等本拍结束才落盘，下一拍生产者已经退休。解法是在 ID 读端口加
   **WB→ID 旁路**。刻意放在 ID 而不是塞进 `regfile`，是为了不给单周期核制造
   组合环（单周期核里 `wdata` 由本次读出的值算出，内部旁路会成环）。
4. **`mem_store_data_q` 只截了低 32 位** —— 非对齐的 `SW` 会跨越字边界，
   高 32 位是落到下一个字的部分，必须整个 64 位窗口带过来。
   单周期版是 64 位直连所以没这个问题，流水线里被流水线寄存器悄悄截断了，
   只在 `ma_data`（非对齐存储）上暴露。
5. **CSR 的读写都放在 EX** —— 这样相邻 CSR 指令之间天然无 RAW 冒险。
   若把 CSR 写放到 MEM/WB，`csrw mepc, t0` 隔一两条就 `mret` 的序列会读到旧值。
6. **bubble 用 valid 位表示**，不靠清空控制信号 —— 后者漏一位就是"幽灵写回"。

### 阶段 4：M-mode 异常/中断精确提交 ✅ 已完成
- 异常在 MEM 级提交，flush 年轻指令；`mret` 恢复；软件/定时器/外部中断
- **验收**：自研异常测试（ecall/ebreak/非法指令/错位访问/定时器中断/mret 返回）逐条核对；
  riscv-tests `rv32ui-p-*` 与 `rv32mi-p-*` PASS；波形确认异常精确提交

**验收结果（实测）**：

| 项 | 结果 |
|---|---|
| `make riscv-test-pipe` | rv32ui **42/42** + rv32mi **16/16** |
| `make riscv-test-single` | rv32ui **42/42** + rv32mi **16/16** |
| `make irq-test`（自研汇编） | **PASS**，180 周期 |
| 反面验证（不给中断源） | 正确失败（tohost=11），证明测试本身有效 |

自研测试 `sw/irq/main.S` 覆盖两条路径，每条都校验 `mcause` / `mstatus.MIE`/`MPIE` /
`mepc` / `mtval`，并验证 `mret` 正确返回：

| 路径 | 期望 | 实测 |
|---|---|---|
| A. `mtvec` 直接模式（mode=0） | 中断跳 BASE = `0x800020EC` | ✅ |
| B. `mtvec` 向量模式（mode=1） | 中断跳 BASE + 4×cause = `0x8000218C` | ✅ |

**中断实现要点**（参考 lowRISC Ibex / NEORV32 / VexRiscv 的做法，源码级核对）：

- 接受点：**MEM 有指令完成时**。此刻"最老的未执行指令"就是 EX/ID/IF 里最老的那条，
  取它作 `mepc`，并把 EX/ID/IF 全部冲掉 —— 不重不漏。
- 优先级：`MEM 异常 > 中断 > EX 异常/跳转/mret`。EX 级那条比正在完成的 MEM 指令年轻，
  会被冲掉重取，所以它的异常和跳转这次都不该生效。
- `mip` **纯组合**：`MSIP` 来自寄存器，`MTIP`/`MEIP` 直接来自硬件输入（零延迟通路）。
- 中断优先级按规范：多个 M 模式中断同时挂起时 **MEI > MSI > MTI**（反直觉但是原文）。
- `mtvec.mode=1` 时**只有中断向量化，异常仍跳 BASE**。
- `mepc` 对中断 = 下一条要执行的指令；对异常 = 出错指令。

**修掉的三个真 bug**：

1. **`mret` 没有冲刷流水线**（阶段 3 遗留）—— 它改了 PC 却没冲刷，错误路径上的
   非法指令继续流进 EX 触发伪异常。`rv32mi-p-ma_fetch` 正是故意在 `mret` 后紧跟
   一条 `unimp` 来抓这个。此前 rv32ui 全过纯属侥幸（错误路径上恰好没有非法指令）。
2. **中断的 off-by-one**：最初写 `mepc = pc_q`（IF 级）却 `flush_ifid` 清掉 ID 级 ——
   而流水线年龄是 `WB > MEM > EX > ID(id_pc_q) > IF(pc_q)`，`pc_q` **更年轻**，
   于是每次中断**静默跳过一条指令**。
3. **中断与 EX 重定向同拍时 PC 不跳**：中断的 CSR 副作用写下去了，但 PC 多路器
   让 `ex_do_redirect` 优先，中断的跳转被吞掉 —— 表现为"中断被记下但没进 handler"。

**已知简化（明确记录，不假装实现）**：

- **PMP 只实现 CSR 与 WARL 语义，不做地址匹配（enforcement）**。对 M 模式而言
  未加锁（L=0）的项本就不参与检查，本核又只有 M 模式，实际影响极小
  （规范原文："PMP can grant permissions to S and U modes... and can revoke
  permissions from M-mode, which by default has full permissions"）。
- **Sdtrig 硬连线为"无触发器"**：`tselect`/`tdata1-3`/`tcontrol` 读出 0、写不保留。
  这是合法的 WARL 行为；`rv32mi-p-breakpoint` 会据此自动跳过各断点阶段。
- RV32 只有 `pmpcfg0`/`pmpcfg2`（`0x3A1`/`0x3A3` 应非法）——**尚未收紧**，列为待办。

### 阶段 5：2 路组相联 Cache
- I-Cache：只读，2 路组相联，LRU
- D-Cache：write-back + write-allocate，2 路组相联，LRU
- **验收**：Cache 开启/关闭下 riscv-tests 结果一致；波形确认 miss stall；命中率统计

### 阶段 6：BTB 动态分支预测
- BTB + 2-bit 饱和计数器（可选 RAS）
- **验收**：预测错误恢复正确，riscv-tests 仍全 PASS；命中率统计；波形确认错误恢复

### 阶段 7：性能测试
- CoreMark / Dhrystone / memcpy / strcmp；对比无 Cache/BTB 的 CPI、IPC
- **验收**：性能对比报告（`docs/performance.md`）

### 阶段 8：文档与交付
- 架构图、流水线图、异常流程图、Cache/BTB 状态机、波形截图、答辩 PPT
- （可选）尝试源码编译 Spike，做逐指令 trace 对比

---

## 验证策略说明（关于「与 Spike 逐指令对比」）

Spike 在本环境不可直接安装，因此采用**三层验证**，其严格程度不低于 Spike 对比：

1. **权威 golden 判据**：`riscv-tests`（`rv32ui-p-*` / `rv32mi-p-*`）自带参考结果比对，
   是 RISC-V ISA 合规性的标准判据。
2. **逐指令架构比对**：自研参考模型（Python 或 SV）与 RTL 每条指令提交后比对
   32 个通用寄存器 + 相关 CSR，等价于「与参考模型逐指令对比」。
3. **trace 级比对**：RTL 输出 `pc / 指令 / 写回 / 寄存器值` 提交 trace，
   与参考模型 trace 做 diff。

阶段 8 若 Spike 编译成功，则将第 2/3 层的参考模型替换为 Spike，即为标准做法。

---

## 硬件接口约定（供确认）

- **取指/数据分离**：I-Mem 与 D-Mem 各一个端口（Harvard 风格），便于后续独立挂 Cache；
  仿真中用统一的 `mem_model` 支持，后期接 SoC 总线。
- **复位向量**：`0x8000_0000`（与 riscv-tests 链接脚本一致）。
- **RTL 语言**：SystemVerilog（可综合子集），仿真用 `-g2012` / Verilator。

---

## 交付物清单

- [ ] 可综合 RTL：`rtl/core/`、`rtl/cache/`、`rtl/bus/`
- [ ] Testbench 与测试程序：`sim/`、`test/`、`sw/`
- [ ] 架构图 / 流水线图 / 异常流程图 / Cache 状态机 / BTB 状态机：`docs/`
- [ ] 波形截图与调试记录：`docs/waveforms/`
- [ ] 性能对比报告：`docs/performance.md`
- [ ] 答辩 PPT 与说明文档
