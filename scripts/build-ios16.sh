#!/usr/bin/env bash
#
# build-ios16.sh — 原版源码 (iOS 16.0 部署目标) + 内置 gs-loc 拦截
#
#   dist/Reloc-TrollStore.ipa   巨魔 (TrollStore) 直接安装, 带 networkextension 授权
#   dist/Reloc-Signed.ipa       证书签名版 (AltStore / SideStore / Sideloadly / ESign)
#   dist/Reloc-Unsigned.ipa     未签名原包
#
# 用法:
#   ./scripts/build-ios16.sh
#   SIGN_IDENTITY="Apple Development: xxx (TEAMID)" ./scripts/build-ios16.sh
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

CONFIG="Release"
DERIVED="build/DerivedData"
APP="$DERIVED/Build/Products/$CONFIG-iphoneos/Reloc.app"
APEX="$APP/PlugIns/RelocTunnel.appex"
DIST="dist"
BIN="$APP/Reloc"

echo "==> 1/5 生成工程 (XcodeGen)"
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "缺少 xcodegen: brew install xcodegen" >&2
  exit 1
fi
xcodegen generate

echo "==> 2/5 编译 (iOS 16.0 部署目标)"
rm -rf "$DIST" && mkdir -p "$DIST"
BUILD_LOG="$DIST/build.log"
set +e
xcodebuild build \
  -project Reloc.xcodeproj \
  -scheme Reloc \
  -configuration "$CONFIG" \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  ARCHS=arm64 \
  ONLY_ACTIVE_ARCH=NO \
  > "$BUILD_LOG" 2>&1
STATUS=$?
set -e
if [ $STATUS -ne 0 ] || [ ! -f "$BIN" ]; then
  echo "编译失败, 完整日志: $BUILD_LOG" >&2
  grep -E "error:" "$BUILD_LOG" | head -60 >&2 || tail -60 "$BUILD_LOG" >&2
  exit 1
fi
echo "  编译通过"

# 扩展必须真的被打进包, 否则免飞行模式功能等于没做
if [ ! -d "$APEX" ]; then
  echo "扩展没有被打进包: $APEX 不存在" >&2
  exit 1
fi
echo "  扩展就位: $(ls -l "$APEX" | tail -1)"

echo "==> 3/5 打包未签名 IPA"
rm -rf build/Payload && mkdir -p build/Payload
cp -a "$APP" build/Payload/Reloc.app
(cd build && zip -qry "../$DIST/Reloc-Unsigned.ipa" Payload)

echo "==> 4/5 打包 TrollStore IPA"
rm -rf build/TrollPayload && mkdir -p build/TrollPayload
cp -a "$APP" build/TrollPayload/Reloc.app
TROLL_APP="build/TrollPayload/Reloc.app"
TROLL_APEX="$TROLL_APP/PlugIns/RelocTunnel.appex"
if command -v ldid >/dev/null 2>&1; then
  ldid -SReloc/Support/Reloc-TrollStore.entitlements "$TROLL_APP/Reloc"
  # 扩展是独立进程, nehelper 只认扩展二进制自己的授权
  ldid -SReloc/Support/Reloc-TrollStore-Appex.entitlements "$TROLL_APEX/RelocTunnel"
else
  echo "  未找到 ldid (brew install ldid), 退化为 ad-hoc 签名 —— 巨魔装完可能无法定位" >&2
  codesign -f -s - "$TROLL_APP/Reloc" || true
  codesign -f -s - "$TROLL_APEX/RelocTunnel" || true
fi
rm -rf "$TROLL_APP/_CodeSignature" "$TROLL_APEX/_CodeSignature"
(cd build && zip -qry "../$DIST/Reloc-TrollStore.ipa" TrollPayload)
echo "  巨魔包: $DIST/Reloc-TrollStore.ipa"

echo "==> 5/5 证书签名 IPA"
if [ -n "${SIGN_IDENTITY:-}" ]; then
  rm -rf build/SignedPayload && mkdir -p build/SignedPayload
  cp -a "$APP" build/SignedPayload/Reloc.app
  SIGNED_APP="build/SignedPayload/Reloc.app"
  SIGNED_APEX="$SIGNED_APP/PlugIns/RelocTunnel.appex"
  # 先签扩展再签主包, 顺序反了主包会记下未签名扩展的摘要
  codesign -f -s "$SIGN_IDENTITY" \
    --entitlements Reloc/Support/Reloc-Sideload-Appex.entitlements \
    --generate-entitlement-der \
    "$SIGNED_APEX"
  codesign -f -s "$SIGN_IDENTITY" \
    --entitlements Reloc/Support/Reloc-Sideload.entitlements \
    --generate-entitlement-der \
    "$SIGNED_APP"
  (cd build && zip -qry "../$DIST/Reloc-Signed.ipa" SignedPayload)
  echo "  证书包: $DIST/Reloc-Signed.ipa"
else
  echo "  跳过 (设置 SIGN_IDENTITY 环境变量即可输出证书签名包)"
fi

echo
echo "完成. 产物在 $DIST/"
ls -lh "$DIST" 2>/dev/null || true
