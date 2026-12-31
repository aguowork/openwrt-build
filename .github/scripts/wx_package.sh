#!/usr/bin/env bash
# 拉取指定版本的 VUE-OpenWrt-Wireless 并组装为 OpenWrt 本地软件包 package/wx-wireless。
# 可用环境变量：
#   RECIPE_ROOT      本仓库根目录（默认脚本所在仓库）
#   SOURCE_DIR       OpenWrt 源码目录（默认 $RECIPE_ROOT/openwrt）
#   WX_REF           覆盖 configs/wx-package.env 中的默认 ref（SHA / tag / branch）
#   WX_REPO_TOKEN    可选：仅当主仓为私有或拉取私有 fork 时才需要的只读 PAT（公开仓库无需提供）
#   WX_LOCAL_DIR     本地联调：直接使用本地 VUE-OpenWrt-Wireless 目录（不 clone）
#   WX_SKIP_BUILD    为 true 且已有 dist/index.html 时跳过前端构建（仅本地联调用）
set -Eeuo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
RECIPE_ROOT=$(cd "${RECIPE_ROOT:-$SCRIPT_DIR/../..}" && pwd)
SOURCE_DIR="${SOURCE_DIR:-$RECIPE_ROOT/openwrt}"
export RECIPE_ROOT SOURCE_DIR
mkdir -p "$RECIPE_ROOT/.work"

# shellcheck source=network.sh
source "$RECIPE_ROOT/.github/scripts/network.sh"

if [[ -z ${WX_REF:-} ]]; then
    # shellcheck source=/dev/null
    source "$RECIPE_ROOT/configs/wx-package.env"
fi
WX_REPO="${WX_REPO:-https://github.com/aguowork/VUE-OpenWrt-Wireless.git}"
: "${WX_REF:?未定义 WX_REF}"

tmp=''
cleanup() {
    if [[ -n ${tmp:-} ]]; then rm -rf -- "$tmp"; fi
    return 0
}
trap cleanup EXIT
trap 'echo "::error file=wx_package.sh,line=$LINENO::简路由软件包准备失败"' ERR

if [[ -n ${WX_LOCAL_DIR:-} ]]; then
    [[ -d $WX_LOCAL_DIR ]] || { echo "WX_LOCAL_DIR 目录不存在：$WX_LOCAL_DIR" >&2; exit 1; }
    src_dir=$(cd "$WX_LOCAL_DIR" && pwd)
    [[ -f $src_dir/scripts/stage-package.mjs ]] || {
        echo "目录缺少 scripts/stage-package.mjs（请确认主仓已包含包化脚本）：$src_dir" >&2
        exit 1
    }
    wx_commit=$(git -C "$src_dir" rev-parse HEAD 2>/dev/null || printf 'local')
    [[ -z $(git -C "$src_dir" status --porcelain 2>/dev/null) ]] || wx_commit="${wx_commit}-dirty"

    if [[ ${WX_SKIP_BUILD:-false} != true || ! -f $src_dir/dist/index.html ]]; then
        if [[ ! -d $src_dir/node_modules ]]; then
            (cd "$src_dir" && npm ci --no-audit --no-fund)
        fi
        (cd "$src_dir" && npm run build)
    fi
else
    tmp=$(mktemp -d "$RECIPE_ROOT/.work/wx-src.XXXXXX")
    src_dir="$tmp/repo"

    # 完整克隆（不启用 --filter，避免 checkout 时对未缓存 blob 发起无 header 的二次拉取）。
    # 公开仓库直接匿名 HTTPS 克隆；可选 WX_REPO_TOKEN 供私有 fork 使用。
    if [[ -n ${WX_REPO_TOKEN:-} ]]; then
        auth_b64=$(printf 'x-access-token:%s' "$WX_REPO_TOKEN" | base64 -w0)
        git_clone "$src_dir" --no-checkout \
            -c "http.https://github.com/.extraheader=AUTHORIZATION: basic $auth_b64" \
            -- "$WX_REPO"
    else
        git_clone "$src_dir" --no-checkout -- "$WX_REPO"
    fi
    git -C "$src_dir" checkout --detach "$WX_REF"
    wx_commit=$(git -C "$src_dir" rev-parse HEAD)

    [[ -f $src_dir/scripts/stage-package.mjs ]] || {
        echo "提交 $WX_REF 缺少 scripts/stage-package.mjs（尚未包含包化改动）" >&2
        exit 1
    }
    (cd "$src_dir" && npm ci --no-audit --no-fund && npm run build)
fi

pkg_dest="$SOURCE_DIR/package/wx-wireless"
node "$src_dir/scripts/stage-package.mjs" --package-dir "$pkg_dest"

# 兜底检查组装产物完整性。
[[ -f $pkg_dest/Makefile && -f $pkg_dest/files/www/wx/index.html ]] || {
    echo "简路由包源组装不完整：$pkg_dest" >&2
    exit 1
}
! grep -q '@WX_PKG_' "$pkg_dest/Makefile"

sources_lock="$RECIPE_ROOT/.work/sources.lock"
if [[ ! -f $sources_lock ]]; then
    printf 'kind\tname\turl\tref\tcommit\n' > "$sources_lock"
fi
printf 'package\twx-wireless\t%s\t%s\t%s\n' "$WX_REPO" "$WX_REF" "$wx_commit" >> "$sources_lock"

echo "简路由软件包已就绪：package/wx-wireless（ref=$WX_REF commit=$wx_commit）"
