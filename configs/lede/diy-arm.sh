#!/bin/bash
#
# Copyright (c) 2019-2020 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-ARMv8.sh
# Description: OpenWrt DIY script part 2 (After Update feeds)
#
# ---------------------------
# 修正默认 LAN IP 与主机名（兼容新版 Lede）
# ---------------------------

# 目标配置
NEW_IP="192.168.1.2"
NEW_HOST="fang"

# 1️⃣ 修改 config_generate（防止旧逻辑仍生效）
find package/base-files -type f -name config_generate -exec sed -i "s/192\.168\.1\.1/${NEW_IP}/g" {} +
find package/base-files -type f -name config_generate -exec sed -i "s/\bLEDE\b/${NEW_HOST}/g" {} +

# 2️⃣ 修改新版 /etc/board.d/99-lan-ip 默认 LAN IP（若存在）
if grep -q "99-lan-ip" package/base-files/Makefile 2>/dev/null; then
    echo "🧩 Detected new 99-lan-ip system, patching default IP..."
    sed -i "s/192\.168\.1\.1/${NEW_IP}/g" package/base-files/Makefile
fi

# 3️⃣ 修改 generate_static_system 主机名（LEDE -> fang）
find package/base-files -type f -exec sed -i "s#set system.@system\[-1\]\.hostname='LEDE'#set system.@system[-1].hostname='${NEW_HOST}'#g" {} +

# 4️⃣ 打印确认（在 Actions 日志里可见）
echo "🔍 Verifying IP/hostname replacements:"
grep -RIn --exclude-dir=.git -E "${NEW_IP}|${NEW_HOST}" package/base-files || echo "⚠️ 未找到替换行，可能源结构变动"



sed -i 's/os.date()/os.date("%Y-%m-%d %H:%M:%S")/g' package/lean/autocore/files/arm/index.htm

# Enable AAAA
sed -i 's/filter_aaaa	1/filter_aaaa	0/g' package/network/services/dnsmasq/files/dhcp.conf

# Timezone
#sed -i "s/'UTC'/'CST-8'\n   set system.@system[-1].zonename='Asia\/Shanghai'/g" package/base-files/files/bin/config_generate

# Change default theme
#sed -i 's#luci-theme-bootstrap#luci-theme-opentomcat#g' feeds/luci/collections/luci/Makefile
#sed -i '/set luci.main.mediaurlbase=\/luci-static\/bootstrap/d' feeds/luci/themes/luci-theme-bootstrap/root/etc/uci-defaults/30_luci-theme-bootstrap

# Add additional packages
rm -rf feeds/passwall_packages/geoview
rm -rf feeds/luci/applications/luci-app-mosdns
rm -rf feeds/luci/applications/luci-app-filetransfer
rm -rf feeds/packages/net/{alist,adguardhome,mosdns,xray*,v2ray*,v2ray*,sing*,smartdns}
rm -rf feeds/packages/utils/v2dat
rm -rf feeds/small/hysteria
rm -rf feeds/small/luci-app-bypass
rm -rf feeds/small/luci-app-ssr-plus
#rm -rf feeds/packages/lang/golang
#git clone https://github.com/kenzok8/golang feeds/packages/lang/golang
#git clone --depth=1 https://github.com/Leo-Jo-My/luci-theme-opentomcat.git package/luci-theme-opentomcat
#sed -i 's|^PKG_VERSION.*|PKG_VERSION:=25.8.3|' feeds/small/xray-core/Makefile
#sed -i 's|^PKG_HASH.*|PKG_HASH:=a7d3785fdd46f1b045b1ef49a2a06e595c327f514b5ee8cd2ae7895813970b2c|' feeds/small/xray-core/Makefile

# diy.sh - 固定多个仓库的指定目录到特定 commit

set -e

# ---------------------------
# 修复 luci-app-amlogic 安装成功后按钮仍显示 Installing 的问题
# 兼容源码空格/换行差异；只修改前端状态显示，不改刷机流程
# ---------------------------
python3 <<'PY_AMLOGIC_BUTTON_PATCH'
from pathlib import Path
import re

roots = [Path("feeds"), Path("package")]
candidates = []
for root in roots:
    if root.exists():
        candidates.extend(
            p for p in root.rglob("install.js")
            if p.is_file()
            and p.as_posix().endswith("/htdocs/luci-static/resources/view/amlogic/install.js")
        )
candidates = list(dict.fromkeys(candidates))

if len(candidates) != 1:
    raise SystemExit("❌ luci-app-amlogic install.js 定位异常：" + ", ".join(map(str, candidates)))

path = candidates[0]
data = path.read_text()

# 已修复则保持不动，确保重复编译安全。
if "const statusLine = line.toLowerCase();" in data and "statusLine.indexOf('successful')" in data and "statusLine.indexOf('failed')" in data:
    print(f"ℹ️ 安装按钮状态补丁已经存在：{path}")
else:
    success_pattern = re.compile(
        r"if\s*\(\s*line\.indexOf\('Successfully'\)\s*!==\s*-1\s*\|\|\s*line\.indexOf\('successful'\)\s*!==\s*-1\s*\)\s*\{"
    )
    fail_pattern = re.compile(
        r"else\s+if\s*\(\s*line\.indexOf\('Failed'\)\s*!==\s*-1\s*\|\|\s*line\.indexOf\('failed'\)\s*!==\s*-1\s*\|\|\s*line\.indexOf\('Error'\)\s*!==\s*-1\s*\|\|\s*line\.indexOf\('error'\)\s*!==\s*-1\s*\)\s*\{"
    )
    if len(success_pattern.findall(data)) != 1 or len(fail_pattern.findall(data)) != 1:
        raise SystemExit(f"❌ {path} 的成功/失败判断结构与预期不同，停止编译，未写入补丁")
    data = success_pattern.sub("const statusLine = line.toLowerCase();\n\t\t\t\t\tif (statusLine.indexOf('successful') !== -1) {", data, count=1)
    data = fail_pattern.sub("else if (statusLine.indexOf('failed') !== -1 || statusLine.indexOf('error') !== -1) {", data, count=1)
    path.write_text(data)
    print(f"✅ 已修复安装按钮状态判断：{path}")

check = path.read_text()
if "const statusLine = line.toLowerCase();" not in check or "statusLine.indexOf('successful')" not in check or "statusLine.indexOf('failed')" not in check:
    raise SystemExit("❌ 安装按钮状态补丁最终验证失败")
print("✅ luci-app-amlogic 安装按钮状态补丁验证通过")
PY_AMLOGIC_BUTTON_PATCH

# ---------------------------
# 修复概览页在线用户数及在线主机红绿灯
# ARM / x86 单网口单臂路由：LAN 固定使用 eth0
# ---------------------------
python3 <<'PY_ONLINE_STATUS_PATCH'
from pathlib import Path
import re

roots = [Path("package"), Path("feeds")]

def source_files(filename):
    found = []
    for root in roots:
        if root.exists():
            found.extend(p for p in root.rglob(filename) if p.is_file())
    return list(dict.fromkeys(found))

# 1. 修复 rpcd 后台在线用户数统计。
rpc_candidates = []
for path in source_files("luci"):
    try:
        data = path.read_text()
    except (OSError, UnicodeError):
        continue
    if "getOnlineUsers" in data and "open('/proc/net/arp'" in data:
        rpc_candidates.append((path, data))

if len(rpc_candidates) != 1:
    raise SystemExit(
        "❌ getOnlineUsers 后台文件定位异常："
        + ", ".join(str(p) for p, _ in rpc_candidates)
    )

rpc, data = rpc_candidates[0]
start = data.find("getOnlineUsers")
end = data.find("\n        }\n};", start)
if end < 0:
    end = min(len(data), start + 3000)
block = data[start:end]

if "br-lan" in block:
    block_new = block.replace("br-lan", "eth0")
    data = data[:start] + block_new + data[end:]
    rpc.write_text(data)
    print(f"✅ 在线用户数统计已改为 eth0：{rpc}")
elif "eth0" in block:
    print(f"ℹ️ 在线用户数统计已经是 eth0：{rpc}")
else:
    raise SystemExit("❌ getOnlineUsers 中未找到可识别的 LAN 接口条件，停止编译")

# 2. 修复 LuCI 在线主机列表 ARP 接口判断。
js_candidates = []
for path in source_files("40_dhcp.js"):
    try:
        data = path.read_text()
    except (OSError, UnicodeError):
        continue
    if "arpLeases" in data:
        js_candidates.append((path, data))

if len(js_candidates) != 1:
    raise SystemExit(
        "❌ 40_dhcp.js 定位异常："
        + ", ".join(str(p) for p, _ in js_candidates)
    )

js, data = js_candidates[0]
match = re.search(r'arpLeases\s*\(\s*arp\s*\)\s*\{', data)
if not match:
    raise SystemExit(f"❌ 无法定位 arpLeases(arp) 函数：{js}")

next_method = re.search(r'\n\s*[A-Za-z_$][\w$]*\s*\([^)]*\)\s*\{', data[match.end():])
func_end = match.end() + next_method.start() if next_method else len(data)
func = data[match.start():func_end]

pattern = re.compile(r"(fields\s*\[\s*5\s*\]\s*!=\s*)(['\"])br-lan\2")
if pattern.search(func):
    func = pattern.sub(lambda m: m.group(1) + m.group(2) + "eth0" + m.group(2), func, count=1)
    data = data[:match.start()] + func + data[func_end:]
    js.write_text(data)
    print(f"✅ 在线主机检测已改为 eth0：{js}")
elif re.search(r"fields\s*\[\s*5\s*\]\s*!=\s*(['\"])eth0\1", func):
    print(f"ℹ️ 在线主机检测已经是 eth0：{js}")
else:
    raise SystemExit(
        f"❌ 已找到 {js}，但 arpLeases() 中接口判断格式与预期不同，停止编译"
    )

# 3. 最终验证。
rpc_check = rpc.read_text()
rpc_start = rpc_check.find("getOnlineUsers")
rpc_end = rpc_check.find("\n        }\n};", rpc_start)
rpc_block = rpc_check[rpc_start:rpc_end if rpc_end >= 0 else len(rpc_check)]
if "eth0" not in rpc_block or "br-lan" in rpc_block:
    raise SystemExit("❌ 在线用户数统计最终验证失败")

js_check = js.read_text()
js_match = re.search(r'arpLeases\s*\(\s*arp\s*\)\s*\{', js_check)
js_next = re.search(r'\n\s*[A-Za-z_$][\w$]*\s*\([^)]*\)\s*\{', js_check[js_match.end():])
js_end = js_match.end() + js_next.start() if js_next else len(js_check)
js_func = js_check[js_match.start():js_end]
if not re.search(r"fields\s*\[\s*5\s*\]\s*!=\s*(['\"])eth0\1", js_func):
    raise SystemExit("❌ 在线主机检测最终验证失败")

print("===== 在线状态修复检查 =====")
print(f"RPC：{rpc}")
print(f"DHCP：{js}")
print("✅ 在线用户数与在线主机状态均已设置为 eth0")
PY_ONLINE_STATUS_PATCH


# ---------------------------
# 修复 Linux 6.18.69+ ARM64 XOR NEON 模块打包依赖
# 6.18.69 稳定版回移植：新模块名为 xor-neon-arm64.ko，基础 xor.ko 仍在 crypto/；兼容旧版
# ---------------------------
LIB_MK="package/kernel/linux/modules/lib.mk"
if [ -f "$LIB_MK" ]; then
    python3 - "$LIB_MK" <<'PY'
import pathlib, re, sys

path = pathlib.Path(sys.argv[1])
text = path.read_text()
pattern = re.compile(
    r"define KernelPackage/lib-xor\n.*?^endef",
    re.M | re.S
)
match = pattern.search(text)
if not match:
    raise SystemExit("❌ 未找到 KernelPackage/lib-xor，停止编译，避免补丁静默失效")

old = match.group(0)
if "xor-neon-arm64.ko" in old and "$(LINUX_DIR)/crypto/xor.ko" in old:
    print("ℹ️ lib-xor 新旧模块及基础 xor.ko 规则均已正确，跳过重复修补")
else:
    new = """define KernelPackage/lib-xor
  SUBMENU:=$(LIB_MENU)
  TITLE:=XOR blocks algorithm support
  HIDDEN:=1
  KCONFIG:=CONFIG_XOR_BLOCKS
ifneq ($(wildcard $(LINUX_DIR)/arch/$(LINUX_KARCH)/lib/xor-neon-arm64.ko),)
  FILES:= \\
    $(LINUX_DIR)/crypto/xor.ko \\
    $(LINUX_DIR)/arch/$(LINUX_KARCH)/lib/xor-neon-arm64.ko
  AUTOLOAD:=$(call AutoProbe,xor-neon-arm64 xor)
else ifneq ($(wildcard $(LINUX_DIR)/arch/$(LINUX_KARCH)/lib/xor-neon.ko),)
  FILES:= \\
    $(LINUX_DIR)/crypto/xor.ko \\
    $(LINUX_DIR)/arch/$(LINUX_KARCH)/lib/xor-neon.ko
  AUTOLOAD:=$(call AutoProbe,xor-neon xor)
else
  FILES:=$(LINUX_DIR)/crypto/xor.ko@lt7.3 \\
    $(LINUX_DIR)/lib/raid/xor/xor.ko@ge7.3
  AUTOLOAD:=$(call AutoProbe,xor)
endif
endef"""
    text = text[:match.start()] + new + text[match.end():]
    path.write_text(text)
    print("✅ 已为 lib-xor 添加 xor-neon-arm64.ko 兼容规则")

check = path.read_text()
block = pattern.search(check).group(0)
if "xor-neon-arm64.ko" not in block or "$(LINUX_DIR)/crypto/xor.ko" not in block:
    raise SystemExit("❌ XOR 补丁验证失败：新 NEON 模块或基础 xor.ko 未纳入 FILES")
print("===== lib-xor 补丁检查 =====")
for line in block.splitlines():
    if "xor-neon" in line or "FILES:=" in line or "AUTOLOAD" in line:
        print(line)
PY
else
    echo "❌ 找不到 $LIB_MK，停止编译"
    exit 1
fi

# ---------------------------
# 补齐 Dockerman 所需的 luci-lib-docker
# kenzo 的 luci-app-dockerman 声明依赖此独立软件包
# ---------------------------
DOCKER_LIB_TMP="$(mktemp -d)"
git clone --depth=1 https://github.com/lisaac/luci-lib-docker.git "$DOCKER_LIB_TMP/repo"

if [ ! -f "$DOCKER_LIB_TMP/repo/collections/luci-lib-docker/Makefile" ]; then
    echo "❌ luci-lib-docker 仓库结构不符合预期，停止编译"
    rm -rf "$DOCKER_LIB_TMP"
    exit 1
fi

rm -rf package/luci-lib-docker
cp -a "$DOCKER_LIB_TMP/repo/collections/luci-lib-docker" package/luci-lib-docker
rm -rf "$DOCKER_LIB_TMP"

echo "===== luci-lib-docker 检查 ====="
test -f package/luci-lib-docker/Makefile
grep -nE '^(PKG_NAME|LUCI_TITLE|LUCI_DEPENDS)' package/luci-lib-docker/Makefile || true
echo "✅ luci-lib-docker 已加入 package/luci-lib-docker"


# 通用函数: 从指定仓库、commit 拉取某个目录
fetch_repo_dir() {
    local REPO_URL=$1   # 仓库地址
    local COMMIT=$2     # commit id
    local SRC_DIR=$3    # 仓库里的目录 (例如 net/openssh)
    local DEST_DIR=$4   # 本地目标目录 (例如 feeds/packages/net/openssh)

    echo "固定 $SRC_DIR 到 $COMMIT 来自 $REPO_URL"

    rm -rf "$DEST_DIR"
    TMP_DIR=$(mktemp -d)

    git -C "$TMP_DIR" init
    git -C "$TMP_DIR" remote add origin "$REPO_URL"
    git -C "$TMP_DIR" config core.sparseCheckout true
    echo "$SRC_DIR/*" > "$TMP_DIR/.git/info/sparse-checkout"

    git -C "$TMP_DIR" fetch --depth=1 origin "$COMMIT"
    git -C "$TMP_DIR" checkout FETCH_HEAD

    mkdir -p "$(dirname $DEST_DIR)"
    mv "$TMP_DIR/$SRC_DIR" "$DEST_DIR"

    rm -rf "$TMP_DIR"

    echo "✅ $DEST_DIR 已固定到 $COMMIT"
}

# ================= 使用示例 =================

# 固定 openssh (packages 仓库)
#fetch_repo_dir \
#    "https://github.com/openwrt/packages.git" \
#    "74abe2d0643d480c6260c1bc3a58e17f0c632f8b" \
#    "net/openssh" \
#    "feeds/packages/net/openssh"
    
# 固定 openssl (lede 仓库）    
#fetch_repo_dir \
#    "https://github.com/coolsnowwolf/lede.git" \
#    "4afbc322bfb064e30871e6d34793ab347402f8e0" \
#    "package/libs/openssl" \
#    "package/libs/openssl"

# 固定 kenzo/luci-app-argone-config    
#fetch_repo_dir \
#    "https://github.com/kenzok8/openwrt-packages.git" \
#    "975682568be6782d568901094ae20d25602e4d62" \
#    "luci-app-argone-config" \
#    "feeds/kenzo/luci-app-argone-config"

# 固定 small/luci-app-openclash    
#fetch_repo_dir \
#    "https://github.com/kenzok8/small.git" \
#    "74f1c2606f0b47b989a1a68a2b4b000123a2f915" \
#    "luci-app-openclash" \
#    "feeds/small/luci-app-openclash"

# Delete mosdns
#rm -rf feeds/packages/net/mosdns

# Update Go Version
#rm -rf feeds/packages/lang/golang && git clone -b 22.x https://github.com/sbwml/packages_lang_golang feeds/packages/lang/golang

#git clone -b 18.06 https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon
#git clone https://github.com/jerrykuku/luci-app-argon-config.git package/luci-app-argon-config

# dockerd去版本验证
#sed -i 's/^\s*$[(]call\sEnsureVendoredVersion/#&/' feeds/packages/utils/dockerd/Makefile

# containerd Has验证
#sed -i 's/PKG_HASH:=.*/PKG_HASH:=skip/g' feeds/packages/utils/containerd/Makefile

sed -i '741a\
                <tr><td width="33%">&#32534;&#35793;&#32773;&#58;&#32;&#83;&#105;&#108;</td><td><a href="https://t.me/passwall2" style="color: black;" target="_blank">&#32676;&#32452;&#38142;&#25509;</a></td></tr>\
                <tr><td width="33%">&#28304;&#30721;&#58;&#32;&#108;&#101;&#100;&#101;</td><td><a href="https://github.com/coolsnowwolf/lede" style="color: black;" target="_blank">&#28304;&#30721;&#38142;&#25509;</a></td></tr>
' package/lean/autocore/files/arm/index.htm

#curl -fsSL https://raw.githubusercontent.com/yunxi993/OpenWrt-ARMv8/main/patch/Makefile > feeds/packages/utils/xfsprogs/Makefile
#curl -fsSL https://raw.githubusercontent.com/Potterli20/packages/master/utils/zstd/Makefile > feeds/packages/utils/zstd/Makefile


# sing-box 指定使用 small feed
./scripts/feeds uninstall sing-box
./scripts/feeds install -p small sing-box

# 检查 sing-box 来源
echo "===== sing-box 来源检查 ====="
ls -l package/feeds/*/sing-box
readlink -f package/feeds/small/sing-box
grep '^PKG_UPSTREAM_VERSION' feeds/small/sing-box/Makefile


