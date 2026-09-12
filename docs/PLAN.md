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

### 阶段 2：5 级流水线化
- IF/ID/EX/MEM/WB 五级寄存器，单发射顺序执行
- **验收**：阶段 1 同一套 riscv-tests 在流水线上全 PASS

### 阶段 3：冒险处理
- EX/MEM→EX、MEM/WB→EX 数据前递；load-use stall；分支/跳转 flush
- **验收**：riscv-tests 全 PASS；波形确认 load-use stall 与分支 flush 各 1 例

### 阶段 4：M-mode 异常/中断精确提交
- 异常在 MEM 级提交，flush 年轻指令；`mret` 恢复；软件/定时器/外部中断
- **验收**：自研异常测试（ecall/ebreak/非法指令/错位访问/定时器中断/mret 返回）逐条核对；
  riscv-tests `rv32ui-p-*` 与 `rv32mi-p-*` PASS；波形确认异常精确提交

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
