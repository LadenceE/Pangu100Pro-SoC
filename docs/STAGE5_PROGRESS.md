# 阶段 5 进度看板（2 路组相联 Cache）

> **本文件是阶段 5 的唯一进度真相。** 每回合收尾时必须更新（见 `AGENTS.md` §2）。
> 叙事背景在 `docs/STAGE5_HANDOFF.md`；本文件只回答两件事：**到哪了**、**下一个动作是什么**。
>
> 最后更新：第 9 次尝试收尾（接口重构已做出可用雏形，但未收口，已归档 `.wip-stage5/`）

---

## 0. 下一步唯一动作 ⬅️ 只做这一件

**修掉取指缓冲的「指令流超前 PC 2 条」缺陷**，位置与证据如下：

| 项 | 内容 |
|---|---|
| 文件 | `.wip-stage5/rv32i_pipeline.sv`（接口重构版） |
| 信号 | `ifq_push` / `ifq_pop` / `ifq_bypass` / `ifq_cnt` 的互斥关系 |
| 现象 | `rv32ui` 只有 **27/42** 通过；失败集 = 全部分支/跳转 + 访存类（auipc/beq/bge/bgeu/blt/bltu/bne/fence_i/jal/jalr/ld_st/ma_data/sb/sh/st_ld） |
| 已定位 | trace 显示 `id=(80000004, 30401073)` —— **PC 与指令不成对**，指令流整体超前 PC 约 2 条。直线代码全过、控制流全挂，正是这个特征 |
| 已试过（无效） | ① 重定向时 `head<=tail` 部分保留 → 改为**整体清空**（保留）② `ifq_bypass` 与 `ifq_pop` 互斥（保留）③ 完全去掉 bypass 只用缓冲 → **直接挂死**，已回退 |
| 收窄后 | 怀疑 `ifq_cnt` 是**本拍旧值**，而 push/pop 依据它做互斥判断 —— 需要改成"用次态计数做判断"，或改成经典的 head/tail 相等即空（不依赖 cnt） |
| 验证命令 | `bash .wip-stage5/run_new.sh rv32ui`（需先按 §2 恢复工作树并编译 `tb_pipe_mem.vvp`） |

---

## 1. 验收判据（来自 `docs/PLAN.md`，全绿才算阶段 5 完成）

- [ ] I-Cache：只读，2 路组相联，LRU
- [ ] D-Cache：write-back + write-allocate，2 路组相联，LRU
- [ ] **Cache 开 / 关下 riscv-tests 结果一致**
- [ ] 波形确认 miss stall
- [ ] 命中率统计（`+METRICS=1`）

---

## 2. ✅ 已验证通过 —— 别推翻

| 项 | 证据 |
|---|---|
| 阶段 0–4 全绿 | `make check-full`：rv32ui 42/42 ×2 + rv32mi 16/16 + irq PASS |
| `mem_model` 分层重构（旧契约） | 同上 |
| **新接口契约 + `mem_sync`**（第 9 次） | `.wip-stage5/`：`cctiny` / `cachetest` / `hello` **三个程序全 PASS** |
| 3 个 Cache 模块结构 + lint | `.wip-stage5/i_cache.sv` 等 |
| D$ 能走完 REFILL→COMMIT 并提交 store | `cctiny` trace（见 HANDOFF §12.2） |

---

## 3. 已修掉的真 bug（按发现顺序，都是机理级）

1. `imem_valid` 漏连 → 取指恒 X（HANDOFF §4.1）
2. `mem_trap` 误判非访存指令 → `jal` 判 access fault（§4.2）
3. `ex_store_be` 只有 8 位 → 非对齐 store 丢字节（§4.3）
4. iverilog 函数内数组读取不重触发（§6.1）
5. 端口方向 LRM 12.3.8 → 父端口恒 X（§9.1、§12.1）
6. `refill_rdy` 与 grant 相与 → 突发数据全丢（§9.2）
7. I$ 填充期间无法服务同行命中（§9.3）
8. `imem_ready` 未参与 PC 控制 → 每拍 miss（§9.4）
9. `meta[idx][way] <= 1'b1` 整字赋 1 位 → 清掉另一路 valid（§10.1）
10. `line_mem` 地址与数据差一拍 → 整行错位一个字（§9.1(1)）
11. 行填充漏最后一拍（§9.1(2)）
12. refill 请求必须电平语义（§12.1(2)）
13. 仲裁必须单一所有者 + 仅在获权那拍发脉冲（§12.1(3)）
14. **write-back 的完成判据必须看"提交"而非总线**（§12.3，验证学教训）
15. **`mem_sync` 读数据必须寄存并与 ready 同拍**（第 9 次；否则地址与数据错开一拍）

---

## 4. `.wip-stage5/` 资产清单

| 文件 | 说明 |
|---|---|
| `stage5-if-refactor.patch` | 第 9 次接口重构的完整改动（`git apply` 即恢复） |
| `mem_sync.sv` / `tb_pipe_mem.sv` | 新契约的存储器模型与验证台（**可编译、三个程序可跑通**） |
| `rv32i_pipeline.sv` / `rv32i_core.sv` | 接口重构版的核（端口已改为 `o_*/i_*` 契约） |
| `run_new.sh` | 用新接口 TB 跑 rv32ui/rv32mi 的脚本 |
| `i_cache.sv` / `d_cache.sv` / `cache_ctrl.sv` / `tb_cache_unit.sv` | 前几次的 Cache 实现与单元台 |
