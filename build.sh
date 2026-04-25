#!/bin/bash
set -e

APP_NAME="DockSwitcher"
BUILD_DIR=".build/release"
APP_BUNDLE="$APP_NAME.app"

echo "🧹 重置辅助功能权限（避免旧条目残留）..."
tccutil reset Accessibility com.dockswitcher.app 2>/dev/null || true

echo "🔨 编译 Release 版本..."
swift build -c release

echo "📦 打包 $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"

cp "$BUILD_DIR/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/"
cp Info.plist "$APP_BUNDLE/Contents/"

echo "🔏 签名 $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "✅ 构建完成: $APP_BUNDLE"
echo ""
echo "使用方法:"
echo "  1. 双击 $APP_BUNDLE 运行（或 open $APP_BUNDLE）"
echo "  2. 首次运行需在 系统设置 > 隐私与安全 > 辅助功能 中授权"
echo "  3. 授权后重新启动应用"
echo "  4. 使用 Option + 1~9 切换 Dock 栏对应位置的应用"
echo ""
echo "⚠️  重新编译后，需在 系统设置 > 隐私与安全 > 辅助功能 中"
echo "   先移除旧的 DockSwitcher 条目，再重新授权新版本"
echo ""
echo "如需开机自启，可将 $APP_BUNDLE 拖入 系统设置 > 通用 > 登录项"
