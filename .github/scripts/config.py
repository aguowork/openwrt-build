"""合并设备、公共与功能配置，并校验设备、插件及功能是否生效。"""

import argparse
from pathlib import Path
import re
import sys


FEATURE_PACKAGES = {
    "passwall": {"luci-app-passwall"},
    "daed": {"luci-app-daed", "daed", "daed-geoip", "daed-geosite"},
}


def read_config(path):
    options = {}
    for number, line in enumerate(Path(path).read_text(encoding="utf-8").splitlines(), 1):
        line = line.strip()
        enabled = re.fullmatch(r"(CONFIG_\w[\w.-]*)=(.+)", line)
        disabled = re.fullmatch(r"# (CONFIG_\w[\w.-]*) is not set", line)
        if enabled:
            options[enabled[1]] = enabled[2]
        elif disabled:
            options[disabled[1]] = "n"
        elif line and not line.startswith("#"):
            raise ValueError(f"{path}:{number}: 无法识别的配置：{line}")
    return options


def format_config(options):
    return "".join(
        f"# {key} is not set\n" if value == "n" else f"{key}={value}\n"
        for key, value in options.items()
    )


def selected_devices(options):
    return {
        key.rsplit("_DEVICE_", 1)[1]
        for key, value in options.items()
        if re.fullmatch(r"CONFIG_TARGET_(?:DEVICE_)?[a-z0-9_]+_DEVICE_[\w.-]+", key)
        and value == "y"
    }


def merge_configs(paths, passwall=False, daed=False):
    options = {}
    for path in paths:
        options.update(read_config(path))
    if not selected_devices(options):
        raise ValueError("显式配置没有选择任何设备。")
    for feature, enabled in (("passwall", passwall), ("daed", daed)):
        for package in sorted(FEATURE_PACKAGES[feature]):
            options[f"CONFIG_PACKAGE_{package}"] = "y" if enabled else "n"
    return format_config(options)


def required_packages(options):
    return {
        key.removeprefix("CONFIG_PACKAGE_")
        for key, value in options.items()
        if key.startswith("CONFIG_PACKAGE_") and value == "y"
        and not key.startswith("CONFIG_PACKAGE_luci-app-wechatpush_")
    }


def verify_config(required_path, actual_path):
    required = read_config(required_path)
    actual = read_config(actual_path)
    errors = []
    for key, value in required.items():
        resolved = actual.get(key, "n")
        if value == resolved or (value == "m" and resolved == "y"):
            continue
        # m 只生成独立软件包，不会编入固件；关闭的应用不得成为内置包。
        if value == "n" and resolved != "y":
            continue
        errors.append(f"显式配置未生效：{key}: {value} -> {resolved}")
    wanted = selected_devices(required)
    if not wanted:
        errors.append("显式配置没有选择任何设备。")
    selected = selected_devices(actual)
    if wanted != selected:
        errors.append(f"镜像设备不符：期望 {sorted(wanted)}，实际 {sorted(selected)}")
    if errors:
        raise ValueError("\n".join(errors) + "\n请检查上游与插件版本的兼容性，不自动修改源码。")
    print("设备、指定插件和功能配置检查通过。")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    merge = commands.add_parser("merge")
    merge.add_argument("--passwall", action="store_true")
    merge.add_argument("--daed", action="store_true")
    merge.add_argument("paths", nargs="+", type=Path)
    verify = commands.add_parser("verify")
    verify.add_argument("required", type=Path, help="显式配置")
    verify.add_argument("actual", type=Path, help="make defconfig 解析后的实际配置")
    args = parser.parse_args()
    try:
        if args.command == "merge":
            print(merge_configs(args.paths, args.passwall, args.daed), end="")
        else:
            verify_config(args.required, args.actual)
    except (OSError, ValueError) as error:
        print(error, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
