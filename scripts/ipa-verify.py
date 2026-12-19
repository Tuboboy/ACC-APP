#!/usr/bin/env python3
"""校验未签名 ipa，并刷新 native-ios/version.json（App 内检查更新读取的清单）

用法: ipa-verify.py <ipa> <version.json 输出路径> [更新说明]
"""
import hashlib
import json
import os
import plistlib
import sys
import zipfile


def main() -> int:
    p = sys.argv[1]
    manifest = sys.argv[2] if len(sys.argv) > 2 else ""
    notes = sys.argv[3] if len(sys.argv) > 3 else ""

    z = zipfile.ZipFile(p)
    bad = z.testzip()
    assert bad is None, f"zip 损坏: {bad}"

    info = plistlib.loads(z.read("Payload/ACCNative.app/Info.plist"))
    size = os.path.getsize(p)
    sha = hashlib.sha256(open(p, "rb").read()).hexdigest()
    ver = info["CFBundleShortVersionString"]
    name = os.path.basename(p)
    build = info["CFBundleVersion"]

    open(p + ".sha256", "w").write(f"{sha}  {name}\n")

    if manifest:
        data = {
            "version": ver,
            "build": build,
            "asset": name,
            "url": f"https://github.com/Tuboboy/ACC-APP/releases/download/v{ver}-ios.{build}/{name}",
            "size": size,
            "sha256": sha,
            "notes": notes,
        }
        with open(manifest, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=2)

    print(f"    名称   {info['CFBundleDisplayName']}")
    print(f"    Bundle {info['CFBundleIdentifier']}")
    print(f"    版本   {ver} ({build})")
    print(f"    大小   {size:,} 字节")
    print(f"    SHA256 {sha}")
    if manifest:
        print(f"    清单   {manifest}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
