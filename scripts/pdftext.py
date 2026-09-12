#!/usr/bin/env python3
"""从 PDF 抽取文本（含中文 CID 字体）。

只依赖标准库 zlib —— 本机没有 pdftotext，pip 也要走工程内的 .tools/pyenv。
紫光同创的官方手册大量使用 Identity-H + ToUnicode CMap，普通 strings 抓不出来。

用法:
    pdftext.py <input.pdf> [--out out.txt] [--grep 关键词]

--grep 会打印每个命中处的上下文，用于在几百页手册里定位引脚表、器件型号等。
"""

import argparse
import os
import re
import sys
import zlib


def load_objects(data: bytes) -> dict:
    objs = {}
    for m in re.finditer(rb"(\d+)\s+0\s+obj(.*?)endobj", data, re.S):
        objs[int(m.group(1))] = m.group(2)
    return objs


def get_stream(body: bytes) -> bytes | None:
    m = re.search(rb"stream\r?\n", body)
    if not m:
        return None
    start = m.end()
    end = body.find(b"endstream", start)
    raw = body[start:end]
    if b"FlateDecode" in body[: m.start()]:
        try:
            return zlib.decompress(raw)
        except zlib.error:
            try:
                return zlib.decompressobj().decompress(raw)
            except zlib.error:
                return None
    return raw


def parse_cmap(data: bytes) -> dict:
    mp: dict[int, str] = {}
    txt = data.decode("latin-1")
    for blk in re.findall(r"beginbfchar(.*?)endbfchar", txt, re.S):
        for a, b in re.findall(r"<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>", blk):
            try:
                mp[int(a, 16)] = "".join(
                    chr(int(b[i : i + 4], 16)) for i in range(0, len(b), 4)
                )
            except ValueError:
                pass
    for blk in re.findall(r"beginbfrange(.*?)endbfrange", txt, re.S):
        for lo, hi, dst in re.findall(
            r"<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>", blk
        ):
            for i in range(int(hi, 16) - int(lo, 16) + 1):
                try:
                    mp[int(lo, 16) + i] = chr(int(dst, 16) + i)
                except ValueError:
                    pass
    return mp


def extract(path: str) -> str:
    data = open(path, "rb").read()
    objs = load_objects(data)

    fontmaps = {}
    for num, body in objs.items():
        if b"/ToUnicode" in body:
            m = re.search(rb"/ToUnicode\s+(\d+)\s+0\s+R", body)
            if m and int(m.group(1)) in objs:
                st = get_stream(objs[int(m.group(1))])
                if st:
                    fontmaps[num] = parse_cmap(st)

    name2map = {}
    for body in objs.values():
        for nm, ref in re.findall(rb"/(F\d+)\s+(\d+)\s+0\s+R", body):
            r = int(ref)
            if r in fontmaps:
                name2map.setdefault(nm.decode(), fontmaps[r])

    merged: dict[int, str] = {}
    for m in fontmaps.values():
        merged.update(m)
    for c in range(32, 127):
        merged.setdefault(c, chr(c))

    def decode(h: str, mp: dict) -> str:
        out = []
        if len(h) % 4 == 0:
            for i in range(0, len(h), 4):
                c = int(h[i : i + 4], 16)
                out.append(mp.get(c, merged.get(c, "")))
        else:
            for i in range(0, len(h), 2):
                c = int(h[i : i + 2], 16)
                out.append(mp.get(c, merged.get(c, chr(c) if 32 <= c < 127 else "")))
        return "".join(out)

    chunks = []
    for num in sorted(objs):
        st = get_stream(objs[num])
        if not st or (b"Tj" not in st and b"TJ" not in st):
            continue
        s = st.decode("latin-1")
        cur = None
        buf: list[str] = []
        for tok in re.finditer(
            r"/(F\d+)\s+[\d.]+\s+Tf|\[(.*?)\]\s*TJ|<([0-9A-Fa-f]+)>\s*Tj|\((.*?)\)\s*Tj",
            s,
            re.S,
        ):
            if tok.group(1):
                cur = tok.group(1)
                continue
            mp = name2map.get(cur, merged)
            if tok.group(2):
                for seg in re.finditer(r"<([0-9A-Fa-f]+)>|\((.*?)\)", tok.group(2), re.S):
                    if seg.group(1):
                        buf.append(decode(seg.group(1), mp))
                    else:
                        buf.append(re.sub(r"\\(.)", r"\1", seg.group(2)))
            elif tok.group(3):
                buf.append(decode(tok.group(3), mp))
            elif tok.group(4) is not None:
                buf.append(re.sub(r"\\(.)", r"\1", tok.group(4)))
        t = "".join(buf)
        if t.strip():
            chunks.append(t)

    return "\n".join(chunks)


def main() -> None:
    ap = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    ap.add_argument("pdf")
    ap.add_argument("--out")
    ap.add_argument("--grep", action="append", default=[])
    ap.add_argument("--context", type=int, default=200)
    args = ap.parse_args()

    if not os.path.isfile(args.pdf):
        sys.exit(f"找不到文件: {args.pdf}")

    text = extract(args.pdf)
    out = args.out or (os.path.splitext(args.pdf)[0] + ".txt")
    with open(out, "w", encoding="utf-8") as f:
        f.write(text)
    print(f"{os.path.basename(args.pdf)} -> {os.path.basename(out)}  ({len(text)} 字符)")

    for kw in args.grep:
        print(f"\n{'=' * 60}\n  搜索: {kw}\n{'=' * 60}")
        hits = 0
        for m in re.finditer(re.escape(kw), text):
            a = max(0, m.start() - args.context)
            b = min(len(text), m.end() + args.context)
            print(f"\n--- 命中 {hits + 1} ---\n{text[a:b]}")
            hits += 1
            if hits >= 6:
                print("\n(命中过多，仅显示前 6 处)")
                break
        if hits == 0:
            print("  (无命中)")


if __name__ == "__main__":
    main()
