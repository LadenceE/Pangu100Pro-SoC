# AGENTS.md — Pangu100Pro-SoC 工作约定

> 本文件由 DSH 在**每个会话自动加载**。动手前先读完 §2 的收尾契约。
> 项目叙事：`docs/HANDOFF.md`（阶段 0–4）、`docs/STAGE5_HANDOFF.md`（阶段 5，39KB，**别通读**，只读当前卡点那一节）。
> 进度真相：**`docs/STAGE5_PROGRESS.md`** ← 每回合必须更新。

---

## 1. 一句话现状

RV32I 五级流水线 SoC（紫光同创 Pangu100Pro，赛题）。
**阶段 0–4 全绿**（`make check-full`：流水线 + 单周期基线各 rv32ui 42/42 + rv32mi 16/16）。
**阶段 5（2 路组相联 Cache）已尝试 7 次仍未收口。**

### ⛔ 这个项目最大的成本

7 次尝试 → 7 份「第 N 次尝试」叙事文档 → **0 次完成**。
每次都在「把阶段五完成」这个**粒度过大的目标**上耗尽上下文，然后写一份交接文档收场。
**§2 的契约就是为了终止这个循环。**

---

## 2. 回合收尾契约（硬性，缺一不可）

**一个回合 = 一个增量。** 结束回合前必须完成这三件事：

1. **绿** — `make check` 必须通过。
   跑红了不许留给下一轮：要么修绿，要么 `git stash` / 回滚到绿，
   并把 WIP 归档进 `.wip-stage5/`（附可 `git apply` 的补丁）。
2. **落盘** — 增量必须 commit。哪怕只是「修好 1 个 bug、整机仍未跑通」也要 commit，
   message 写**确切现象**，例如：
   `fix(cache): D$ COMMIT→IDLE 未落 busy，第二条 store 未重新发起`。
   **未 commit 的工作在中断后等于不存在。**
3. **打勾** — 更新 `docs/STAGE5_PROGRESS.md`：勾掉已完成的增量，
   并把「下一步唯一动作」改成**一条可直接执行的指令**（含文件、信号、命令），
   而不是「继续研究 Cache」。

> **禁止**再新建「阶段 5 第 N 次尝试」长文档。
> 叙事只追加到 `docs/STAGE5_HANDOFF.md` 的当前节；进度一律用勾选框表达。

---

## 3. 单增量原则

**禁止**把「把阶段五完成」当作一个回合的目标。可接受的增量粒度：

- 定位一个 bug 的根因（附最小复现）
- 修好一个 bug 并在**独立单元台**上验证
- 让整机 `+CACHE=2` 多跑过一个指定的 PC 区间
- 打通一项验收判据（见 `STAGE5_PROGRESS.md` §1）

**优先用独立单元验证台**：`sim/tb/tb_cache_unit.sv`
（第 8 次尝试另有 `sim/tb/tb_pipe_mem.sv` + `sim/model/mem_sync.sv`）。
先在单元台验证，再进整机 —— 调 Cache 不要每次都去碰共用 TB。

---

## 4. 上下文预算

- 不要等上下文被自动截断。**在还剩约 1/3 时就主动收尾**（走 §2 三步）。
- 长输出重定向到文件再看，别把整个仿真日志灌进上下文：`make check-full 2>&1 | tail -40`
- 别通读 `docs/STAGE5_HANDOFF.md`（39KB）。只读当前卡点那一节。

---

## 5. 验收命令（真实 target）

| 命令 | 覆盖 |
|---|---|
| `make check` | toolcheck + lint + fmt-check + sim（**提交门禁**） |
| `make check-full` | check + irq-test + riscv-test（全量） |
| `make riscv-test-pipe` | 流水线 rv32ui |
| `make riscv-test-mi` | M-mode rv32mi |
| `make irq-test` | 中断 / 向量 / mret |
| `make lint` / `make fmt-check` | Verible |

仿真 plusarg（**HEAD** 的 `sim/tb/tb_rv32i_core.sv`）：
`+HEX=` `+TOHOST=` `+IRQ_AT=` `+IRQ_EXT=` `+METRICS=1`（性能/命中率统计）
`+TRACE_STORE=1` `+CYC_WIN=` `+CYC_N=` `+IRQ_DBG=`

> `+CACHE=0/1/2` **不在 HEAD 里** —— 它是集成版 TB 的参数，
> 只存在于 `.wip-stage5/` 与当前工作树的未提交改动中。别在 HEAD 的 TB 里找它。

---

## 6. 验证学陷阱（付过血的成本，别重犯）

1. **编译必须显式检查退出码**，绝不能只看 `grep` 出来的片段 ——
   第 6 次尝试的「结果」因此整轮无效。**用 `make`**（依赖处理正确，编译失败会停）。
2. **改 TB 做文本替换时，每次断言 `count == 1`**。
3. **探针只往文件里写**（`$fwrite`），别在一个 `always` 块里塞多条 `$display`。
4. **write-back Cache 的完成判据必须看「提交」，不是看总线** ——
   D$ 命中写不出现在存储器总线上，靠「看到对 tohost+4 的写」判程序结束会误报 TIMEOUT。
   用 `dbg_st_commit` / `peek_tohost()`。
5. 第 4 条对**阶段 7（CoreMark / UART）同样成立**。

---

## 7. 环境（已验证，别再调研）

| 项 | 值 |
|---|---|
| 工作目录 | `/home/ladence/projects/Pangu100Pro-SoC` |
| OS | WSL2 Ubuntu，**无 sudo**（`no_new_privileges`） |
| 工具链 | 全在工程内 `.tools/`（gitignored）：`source scripts/env.sh` |
| RISC-V GCC | `riscv64-unknown-elf-gcc` 14.2.0，`-march=rv32i_zicsr_zifencei -mabi=ilp32` |
| 仿真 | Icarus Verilog 12.0 + Verilator 5.032 |
| Lint | Verible（`.rules.verible_lint`） |

---

## 8. 长任务：挂 goal，别硬撑

跨多个回合的目标用 DSH 的 goal 机制（`create_goal` + `max_goal_rounds`），它跨回合/重启持久。
注意：**宿主重启或会话 resume 后，goal 的自动续跑会被解除武装** ——
用户说一句「继续 / 恢复」即可重新武装，之后会自动连续推进多个回合。
