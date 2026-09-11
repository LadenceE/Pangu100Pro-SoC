# Pangu100Pro-SoC

基于自研 RISC-V 的边缘 AI 加速 SoC，以盘古 100pro+ 为目标板卡的项目工程。

## 目录结构

```text
Pangu100Pro-SoC/
├── README.md            项目总览与公告要点
├── docs/                公告原文与拆解文档
│   ├── 公告原文.md
│   ├── 微架构规格.md
│   ├── 测评与答辩指标.md
│   └── 分工与里程碑.md
├── rtl/                 RTL 设计
│   ├── core/            RV32I 五级流水线核
│   ├── cache/           2 路组相联 I/D Cache
│   ├── bus/             总线与突发传输（Burst）
│   ├── periph/          基础外设（UART、GPIO 等）
│   └── ai/              边缘 AI 加速单元
├── sim/                 仿真测试平台
├── sw/                  软件与本底层
│   ├── coremark/        CoreMark 环境
│   └── ai-app/          AI 应用场景
├── constr/              紫光同创 PDS 工程与 ILA 约束
├── test/                测试用例与波形分析
└── scripts/             构建与辅助脚本
```
