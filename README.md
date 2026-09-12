# Pangu100Pro-SoC

基于自研 RISC-V 的边缘 AI 加速 SoC，以盘古 100pro+ 为目标板卡的项目工程。
RV32I的架构选型： 5级流水线（IF/ID/EX/MEM/WB）、单发射、顺序执行。
使用开发板：盘古100pro+
提分点：
1.支持 2 路组相联的指令与数据 Cache
2.动态分支预测器BTB
3.完整的 RISC-V 异常/中断处理机制

## 目录结构

```text
Pangu100Pro-SoC/
├── .gitignore
├── README.md            项目总览与公告要点
├── constr/              紫光同创 PDS 工程与 ILA 约束
├── docs/                大赛文档与 RISC-V 手册
│   ├── FPGA 创新设计赛道通知.pdf
│   ├── FPGA 创新设计赛道选题指南（深圳市紫光同创电子有限公司）.pdf
│   └── unpriv-isa-asciidoc.pdf
├── rtl/                 RTL 设计
│   ├── ai/              边缘 AI 加速单元
│   ├── bus/             总线与突发传输（Burst）
│   ├── cache/           2 路组相联 I/D Cache
│   ├── core/            RV32I 五级流水线核
│   └── periph/          基础外设（UART、GPIO 等）
├── scripts/             构建与辅助脚本
├── sim/                 仿真测试平台
├── sw/                  软件与底层
│   ├── ai-app/          AI 应用场景
│   └── coremark/        CoreMark 环境
└── test/                测试用例与波形分析
```
