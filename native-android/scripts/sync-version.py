#!/usr/bin/env python3
"""把 iOS 版的构建号同步给安卓（同一条版本线，安卓不自行编号）。

真源：<iOS 仓>/native-mac/project.yml 的 CURRENT_PROJECT_VERSION / ACCBUILD_NAME / MARKETING_VERSION
（这三个值由 iOS 仓 scripts/version.sh 统一写入，iOS 与 Mac 共用）。
输出：安卓工程根目录 version.json，app/build.gradle.kts 读它决定 versionCode / ACCBUILD_NAME。
用法：python3 scripts/sync-version.py <iOS 仓路径> <输出 version.json>
"""
import json
import os
import re
import sys


def main() -> int:
    repo, out = sys.argv[1], sys.argv[2]
    yml = open(f"{repo}/native-mac/project.yml", encoding="utf-8").read()

    m = re.search(r'CURRENT_PROJECT_VERSION:\s*"?(\d+)', yml)
    if not m:
        print(f"   ✗ {repo}/native-mac/project.yml 里没有 CURRENT_PROJECT_VERSION", file=sys.stderr)
        return 1
    build = int(m.group(1))

    name = re.search(r'ACCBUILD_NAME:\s*"([^"]+)"', yml)
    name = name.group(1) if name else str(build)

    ver = re.search(r'MARKETING_VERSION:\s*"([^"]+)"', yml)
    ver = ver.group(1) if ver else "1.0.0"

    # source 记相对路径，仓库挪位置也不会变成一长串绝对路径
    src = os.path.relpath(os.path.join(repo, "native-mac", "project.yml"),
                          os.path.dirname(os.path.abspath(out)))
    json.dump(
        {"version": ver, "build": build, "name": name, "source": src},
        open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=2,
    )
    print(f"   版本号同源 iOS：{ver} / build {build} / 显示名 {name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
