#!/usr/bin/env python3
"""生成紫光同创 PDS 工程文件（constr/design.pds）。

PDS 的 .pds 是 S-expression 文本。手写容易出错（括号必须平衡、
_version 必须恰好是 1.1.0、_comment 必须是 _flow 的第一个子节点），
所以这里用脚本从 RTL 目录自动生成。

用法:
    gen_pds_project.py [--top soc_top] [--device PG2L100H] [--package FBG676]

默认器件是本项目目标板卡：盘古100Pro+（MES2L676-100HP）
                      = Logos2 / PG2L100H / -6 / FBG676

注意路径：.pds 里记录的源文件路径是**相对 .pds 所在目录**的，
因此 rtl/ 下的文件会写成 ../rtl/xxx.sv。
"""

import argparse
import glob
import os
import sys

PROJ_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONSTR_DIR = os.path.join(PROJ_ROOT, "constr")
PDS_PATH = os.path.join(CONSTR_DIR, "design.pds")

# 目标板卡：盘古100Pro+ / MES2L676-100HP
DEFAULT_DEVICE = "PG2L100H"
DEFAULT_SPEEDGRADE = "-6"
DEFAULT_PACKAGE = "FBG676"

# 顶层模块名（生成时的默认值；也可用 --top 覆盖）
DEFAULT_TOP = "soc_top"

TS = "2026-09-12T16:50:00"


def collect_sources() -> list[str]:
    """收集可综合的 RTL 源文件，排除 testbench 与模板。"""
    pats = ("rtl/**/*.sv", "rtl/**/*.v", "rtl/**/*.svh", "rtl/**/*.vh")
    found = set()
    for pat in pats:
        for p in glob.glob(os.path.join(PROJ_ROOT, pat), recursive=True):
            name = os.path.basename(p)
            if name.endswith(("_tb.sv", "_tb.v", "_tmpl.sv", "_tmpl.v")):
                continue
            # .pds 里用相对 constr/ 的路径
            found.add(os.path.relpath(p, CONSTR_DIR).replace("\\", "/"))
    return sorted(found)


def collect_constraints() -> list[str]:
    out = set()
    for p in glob.glob(os.path.join(PROJ_ROOT, "constr", "*.fdc")):
        if os.path.basename(p) == "design.pds":
            continue
        out.add(os.path.relpath(p, CONSTR_DIR).replace("\\", "/"))
    return sorted(out)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--top", default=DEFAULT_TOP, help=f"顶层模块名，默认 {DEFAULT_TOP}")
    ap.add_argument("--device", default=DEFAULT_DEVICE)
    ap.add_argument("--speedgrade", default=DEFAULT_SPEEDGRADE)
    ap.add_argument("--package", default=DEFAULT_PACKAGE)
    ap.add_argument("--out", default=PDS_PATH)
    args = ap.parse_args()

    srcs = collect_sources()
    cons = collect_constraints()

    if not srcs:
        sys.exit("ERROR: rtl/ 下没有找到任何 RTL 源文件，无法生成工程。\n"
                 "       CPU 尚未实现（见 docs/PLAN.md 阶段 1）。")

    # 顶层所在文件需要标注 + "topname"
    top_file = None
    for s in srcs:
        full = os.path.normpath(os.path.join(CONSTR_DIR, s))
        try:
            if os.path.isfile(full):
                with open(full, encoding="utf-8", errors="replace") as f:
                    body = f.read()
                if f"module {args.top}" in body:
                    top_file = s
                    break
        except OSError:
            continue
    if top_file is None:
        sys.exit(f"ERROR: 在 rtl/ 下找不到定义 `module {args.top}` 的文件。\n"
                 f"       用 --top 指定真正的顶层模块名，或先实现它。")

    L = []
    a = L.append
    a(f'(_flow fab_demo "2022.2-SP6.7.1"')
    # _comment 必须是 _flow 的第一个子节点
    a(f'    (_comment "由 scripts/gen_pds_project.py 自动生成，请勿手工编辑")')
    # _version 必须恰好是 1.1.0
    a(f'    (_version "1.1.0")')
    a(f'    (_status "initial")')
    a(f'    (_project (_option prj_work_dir (_string ".")) (_option prj_impl_dir (_string ".")))')
    a(f'    (_task tsk_setup')
    a(f'        (_widget wgt_select_arch')
    a(f'            (_input (_part (_family Logos2) (_device {args.device})'
      f' (_speedgrade {args.speedgrade}) (_package {args.package}))))')
    a(f'        (_widget wgt_my_design_src')
    a(f'            (_input')
    for s in srcs:
        mark = f' + "{args.top}"' if s == top_file else ""
        a(f'                (_file "{s}"{mark}')
        a(f'                    (_format {"systemverilog" if s.endswith(("sv", "svh")) else "verilog"})'
          f' (_timespec "{TS}"))')
    a(f'            ))')
    if cons:
        a(f'        (_widget wgt_import_logic_con_file')
        a(f'            (_input')
        for c in cons:
            a(f'                (_file "{c}" (_format fdc) (_timespec "{TS}"))')
        a(f'            ))')
    a(f'    )')
    a(f'    (_task tsk_compile      (_command cmd_compile      (_gci_state (_integer 0))))')
    a(f'    (_task tsk_synthesis    (_command cmd_synthesize   (_gci_state (_integer 0))'
      f' (_option selected_syn_tool_opt (_integer 2))))')
    a(f'    (_task tsk_devmap       (_command cmd_devmap       (_gci_state (_integer 0))))')
    a(f'    (_task tsk_pnr          (_command cmd_pnr          (_gci_state (_integer 0))'
      f' (_option fix_hold_violation (_switch ON))))')
    a(f'    (_task tsk_gen_bitstream (_command cmd_gen_bitstream (_gci_state (_integer 0)))))')

    text = "\n".join(L) + "\n"

    # 括号平衡是 PDS 解析的硬要求
    if text.count("(") != text.count(")"):
        sys.exit(f"ERROR: 生成的 .pds 括号不平衡 "
                 f"(= {text.count('(')}  ) = {text.count(')')}")

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        f.write(text)

    print(f"已生成 {os.path.relpath(args.out, PROJ_ROOT)}")
    print(f"  器件   : Logos2 / {args.device} / {args.speedgrade} / {args.package}")
    print(f"  顶层   : {args.top}  ({top_file})")
    print(f"  源文件 : {len(srcs)} 个")
    for s in srcs:
        print(f"      {s}{'   <- top' if s == top_file else ''}")
    print(f"  约束   : {len(cons)} 个  {cons if cons else '(无，引脚约束待补)'}")


if __name__ == "__main__":
    main()
