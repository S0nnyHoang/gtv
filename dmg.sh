#!/bin/bash
# Đóng gói build/GTV-<phiên bản>.dmg: kéo GTV vào Applications rồi mở là xong.
#
# Phát hành cho người khác (khuyến nghị, để Gatekeeper không chặn):
#   xcrun notarytool store-credentials gtv-notary --apple-id ... --team-id ... --password ...   # làm 1 lần
#   DEVELOPER_ID="Developer ID Application: Ten Ban (TEAMID1234)" NOTARY_PROFILE=gtv-notary ./dmg.sh
# Trên CI dùng API key thay cho profile: NOTARY_KEY=<file .p8> NOTARY_KEY_ID=... NOTARY_ISSUER=...
set -euo pipefail
cd "$(dirname "$0")"

./build.sh

VERSION="$(defaults read "$PWD/build/GTV.app/Contents/Info.plist" CFBundleShortVersionString)"
DMG="build/GTV-$VERSION.dmg"
STAGE="build/dmg"

rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R build/GTV.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Hướng dẫn.txt" <<'EOF'
CÀI ĐẶT GTV
1. Kéo GTV vào thư mục Applications.
2. Mở GTV (từ Applications hoặc Spotlight). GTV được chọn làm bộ gõ là xong.

SỬ DỤNG
- Chuyển Anh/Việt: nhấn rồi nhả Command + Shift, hoặc chọn trong menu bộ gõ của macOS.
- Đổi sang bộ gõ khác (tiếng Nhật, ABC...): phím Globe hoặc Control + Space như bình thường.
- GTV tự được chọn khi đăng nhập (tắt được trong menu bộ gõ: "Chọn GTV khi đăng nhập").
- Đổi kiểu gõ (Telex/VNI), bảng mã...: chọn trong menu bộ gõ của macOS.
- Thoát GTV: menu bộ gõ của macOS > Thoát GTV. Mở lại GTV để dùng tiếp.

Nếu macOS báo không mở được vì "không xác định được nhà phát triển":
vào Cài đặt hệ thống > Quyền riêng tư & Bảo mật, kéo xuống và bấm "Vẫn mở".
EOF

hdiutil create -volname "GTV $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" -quiet
rm -rf "$STAGE"

if [ -n "${DEVELOPER_ID:-}" ]; then
    codesign --force --sign "$DEVELOPER_ID" --timestamp "$DMG"
fi
# Notarize: profile trong Keychain (máy cá nhân) hoặc App Store Connect API key (CI).
NOTARY_ARGS=()
if [ -n "${NOTARY_PROFILE:-}" ]; then
    NOTARY_ARGS=(--keychain-profile "$NOTARY_PROFILE")
elif [ -n "${NOTARY_KEY:-}" ]; then
    NOTARY_ARGS=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER")
fi
if [ ${#NOTARY_ARGS[@]} -gt 0 ]; then
    xcrun notarytool submit "$DMG" "${NOTARY_ARGS[@]}" --wait --output-format json > build/notary.json || true
    cat build/notary.json
    id="$(plutil -extract id raw build/notary.json 2>/dev/null || true)"
    if [ "$(plutil -extract status raw build/notary.json 2>/dev/null)" != "Accepted" ]; then
        [ -n "$id" ] && xcrun notarytool log "$id" "${NOTARY_ARGS[@]}" || true
        echo "Notarize thất bại" >&2
        exit 1
    fi
    xcrun stapler staple "$DMG"
    xcrun stapler validate "$DMG"
fi

echo "Đã tạo: $DMG ($(du -h "$DMG" | cut -f1))"
