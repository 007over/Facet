#!/bin/bash
# 用本机 Apple Development 证书 + 通配描述文件签一个 .app，并装到已连接的 iPhone。
# usage: sign-app.sh <path/to/App.app> <bundle-id> [install]
set -euo pipefail

APP="${1:?app path}"
BUNDLE="${2:?bundle id}"
DO_INSTALL="${3:-install}"
CERT="Apple Development: huami1314@yahoo.com (3Y5LSJNLV4)"
PROF="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles/7f78a358-da18-4b89-a025-cb4ab61ac80e.mobileprovision"
DEVICE="00008160-001804112ED0000A"
TEAM="S639XDDS5S"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

cp "$PROF" "$APP/embedded.mobileprovision"

python3 - "$PROF" "$WORK/ent.plist" "$TEAM.$BUNDLE" "$TEAM" <<'PY'
import plistlib, re, sys
prof, out, appid, team = sys.argv[1:5]
raw = open(prof, 'rb').read()
ent = plistlib.loads(re.search(rb'<\?xml.*?</plist>', raw, re.S).group(0))['Entitlements']
ent['application-identifier'] = appid
ent['com.apple.developer.team-identifier'] = team
ent['keychain-access-groups'] = [appid]
ent['get-task-allow'] = True
plistlib.dump(ent, open(out, 'wb'))
print("entitlements:", sorted(ent))
PY

codesign -f -s "$CERT" --generate-entitlement-der --entitlements "$WORK/ent.plist" "$APP"
codesign -v --strict "$APP" && echo "signature ok"

if [ "$DO_INSTALL" = "install" ]; then
  xcrun devicectl device install app --device "$DEVICE" "$APP" 2>&1 | grep -E "bundleID|installationURL|error|App installed" || true
fi
