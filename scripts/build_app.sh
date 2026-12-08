#!/usr/bin/env bash
set -euo pipefail

# 构建 CleanLock.app 发布包（自动检测本机 Developer ID / Apple Development 证书签名，若无则回退到临时签名）
# 用法：
#   ./scripts/build_app.sh            # 打包到 dist/CleanLock.app
#   ./scripts/build_app.sh --install  # 打包并安装到 /Applications/CleanLock.app
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="CleanLock"
BUILD_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
INSTALL_TO_APPS=false

if [[ "${1:-}" == "--install" ]]; then
    INSTALL_TO_APPS=true
fi

# 自动选择最佳签名身份：优先环境变量 SIGN_IDENTITY -> Developer ID Application -> Apple Development -> 临时签名 (-)
resolve_sign_identity() {
    if [[ -n "${SIGN_IDENTITY:-}" ]]; then
        echo "$SIGN_IDENTITY"
        return
    fi

    local identities
    identities="$(security find-identity -v -p codesigning 2>/dev/null | grep -v "CSSMERR_" || true)"

    local dev_id
    dev_id="$(echo "$identities" | grep 'Developer ID Application:' | head -n 1 | awk '{print $2}' || true)"
    if [[ -n "$dev_id" ]]; then
        echo "$dev_id"
        return
    fi

    local apple_dev
    apple_dev="$(echo "$identities" | grep 'Apple Development:' | head -n 1 | awk '{print $2}' || true)"
    if [[ -n "$apple_dev" ]]; then
        echo "$apple_dev"
        return
    fi

    echo "-"
}

echo "==> Building $APP_NAME (release)..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)"
EXECUTABLE="$BIN_PATH/$APP_NAME"
RESOURCE_BUNDLE="$BIN_PATH/${APP_NAME}_${APP_NAME}.bundle"

if [[ ! -f "$EXECUTABLE" ]]; then
    echo "Error: executable not found at $EXECUTABLE" >&2
    exit 1
fi

echo "==> Packaging $APP_BUNDLE..."
# 打包前先退出正在运行的旧版 CleanLock，避免 open 启动时仍复用内存中的旧进程
if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
    echo "==> Stopping running $APP_NAME process..."
    pkill -x "$APP_NAME" || true
    sleep 0.4
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$EXECUTABLE" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

if [[ -f "$ROOT_DIR/Resources/AppIcon.icns" ]]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

if [[ -d "$RESOURCE_BUNDLE" ]]; then
    cp -R "$RESOURCE_BUNDLE" "$APP_BUNDLE/Contents/Resources/"
fi

IDENTITY="$(resolve_sign_identity)"
if [[ "$IDENTITY" == "-" ]]; then
    echo "==> Signing with ad-hoc identity (rebuild may require re-granting Accessibility)..."
    codesign --force --deep --sign - "$APP_BUNDLE"
else
    echo "==> Signing with Apple certificate ($IDENTITY) for persistent Accessibility permission..."
    codesign --force --deep --options runtime --timestamp --sign "$IDENTITY" "$APP_BUNDLE"
fi

codesign --verify --deep --strict "$APP_BUNDLE"

if [[ "$INSTALL_TO_APPS" == true ]]; then
    echo "==> Installing to /Applications/$APP_NAME.app..."
    rm -rf "/Applications/$APP_NAME.app"
    ditto "$APP_BUNDLE" "/Applications/$APP_NAME.app"
    echo "==> Installed at: /Applications/$APP_NAME.app"
else
    echo "==> Done! App bundle created at:"
    echo "    $APP_BUNDLE"
fi
