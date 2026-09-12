#!/usr/bin/env python3
"""ELF -> Verilog $readmemh 十六进制文件。

只依赖 binutils，不需要 pip 包。

用法:
    elf2hex.py <input.elf> <output.hex> [--base 0x80000000]

约定（与 riscv-tests 一致）:
    - 代码基址 0x8000_0000，即存储模型的下标 0。
    - 每行一个 32 位小端字，8 位十六进制，供 `$readmemh` 直接读取。
    - 同步输出 <output>.base 记录基址，供 testbench 校验。
"""

import argparse
import os
import subprocess
import sys
import tempfile

DEFAULT_BASE = 0x8000_0000
OBJCOPY = os.environ.get("RISCV_PREFIX", "riscv64-unknown-elf-") + "objcopy"


def elf_to_binary(elf_path: str) -> bytes:
    """用 objcopy 把 ELF 摊平成裸二进制。

    注意：objcopy 输出 binary 时需要可 seek 的文件，不能用 /dev/stdout，
    因此先落到临时文件再读回。
    """
    fd, tmp = tempfile.mkstemp(suffix=".bin")
    os.close(fd)
    try:
        subprocess.run(
            [OBJCOPY, "-O", "binary", elf_path, tmp],
            check=True, capture_output=True,
        )
        with open(tmp, "rb") as f:
            return f.read()
    except FileNotFoundError:
        sys.exit(f"找不到 {OBJCOPY}，请先 `source scripts/env.sh`")
    except subprocess.CalledProcessError as e:
        sys.exit(f"objcopy 失败: {e.stderr.decode(errors='replace')}")
    finally:
        os.unlink(tmp)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("elf", help="输入 ELF")
    ap.add_argument("hex", help="输出 hex（$readmemh 格式）")
    ap.add_argument("--base", type=lambda s: int(s, 0), default=DEFAULT_BASE,
                    help=f"代码基址，默认 0x{DEFAULT_BASE:08x}")
    args = ap.parse_args()

    blob = elf_to_binary(args.elf)
    if len(blob) % 4:
        blob += b"\x00" * (4 - len(blob) % 4)  # 补齐到字边界

    words = [int.from_bytes(blob[i:i + 4], "little") for i in range(0, len(blob), 4)]

    with open(args.hex, "w") as f:
        f.write("\n".join(f"{w:08x}" for w in words) + "\n")

    with open(args.hex + ".base", "w") as f:
        f.write(f"{args.base:08x}\n")

    print(f"{os.path.basename(args.elf)} -> {os.path.basename(args.hex)}: "
          f"{len(words)} 字 ({len(blob)} 字节), 基址 0x{args.base:08x}, "
          f"末址 0x{args.base + len(blob):08x}")


if __name__ == "__main__":
    main()
