#!/bin/bash
# Offline installer test: fakes ssh/scp and the tablet's xochitl log.
set -eu
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/ssh" <<'SH'
#!/bin/sh
for last; do :; done
echo "$last" >> "$TEST_SSH_LOG"
case "$last" in
    *os-release*) printf '%s' "$TEST_FIRMWARE" ;;
    *"date +%s"*) echo 1000 ;;
    *journalctl*) cat "$TEST_JOURNAL" 2>/dev/null ;;
esac
SH
cat > "$tmp/scp" <<'SH'
#!/bin/sh
touch "$TEST_SCP_MARKER"
SH
chmod +x "$tmp/ssh" "$tmp/scp"
export PATH="$tmp:$PATH" TEST_SCP_MARKER="$tmp/copied" TEST_SSH_LOG="$tmp/ssh.log" \
       TEST_JOURNAL="$tmp/journal" GB_VERIFY_SETTLE=0 GB_VERIFY_TIMEOUT=3
plain() { sed 's/\x1b\[[0-9;]*m//g' "$tmp/result"; }
fail() { echo "FAIL: $*"; plain; exit 1; }
reset() { rm -f "$TEST_SCP_MARKER" "$TEST_SSH_LOG" "$TEST_JOURNAL"; }
processed() { for f in "$@"; do echo "[qmldiff]: Processing file /$f..."; done >> "$TEST_JOURNAL"; }

PAGE="qml/device/view/documentview/DocumentView.qml qml/device/view/navigator/Navigator.qml"
SETTINGS="qml/device/view/settings/Settings.qml qt/qml/xofm/modules/settings/qml/SettingsWindow.qml qt/qml/xofm/modules/library/ui/qml/EditDocumentWindow.qml"
ERASER="qml/device/view/documentview/DeviceSceneView.qml"
GLOBAL="qt/qml/xofm/modules/gestures/global/qml/GesturesWindow.qml"

# 1. Any firmware version is accepted; clean log -> defaults installed and verified
export TEST_FIRMWARE=9.99.0.1
reset; processed $PAGE $SETTINGS
./install.sh -y > "$tmp/result" || fail "clean install exited non-zero"
plain | grep -q 'Firmware: 9.99.0.1' || fail "firmware not shown"
plain | grep -q 'Deployed 2 module(s)' || fail "defaults not deployed"
plain | grep -q 'All patches applied cleanly' || fail "clean log not reported"
test -f "$TEST_SCP_MARKER" || fail "nothing copied"
if grep -q 'rm -f .*ghostbuster-page' "$TEST_SSH_LOG"; then fail "removed a good module"; fi

# 2. All four modules; Settings fails to patch, Eraser fails to load -> both removed
reset; processed $PAGE
echo "[qmldiff]: Processing file /qml/device/view/settings/Settings.qml..." >> "$TEST_JOURNAL"
echo "[qmldiff]: Error while processing file tree: Cannot replace substream - not found!" >> "$TEST_JOURNAL"
processed $GLOBAL
echo "[qmldiff]: Failed to load file /home/root/xovi/exthome/qt-resource-rebuilder/ghostbuster-eraser.qmd: missing hash" >> "$TEST_JOURNAL"
printf 'y\ny\ny\ny\n' | ./install.sh > "$tmp/result" || fail "install with failures exited non-zero"
plain | grep -q 'Deployed 4 module(s)' || fail "all four not deployed"
grep -q 'rm -f .*/ghostbuster-settings.qmd' "$TEST_SSH_LOG" || fail "settings not removed"
grep -q 'rm -f .*/ghostbuster-eraser.qmd' "$TEST_SSH_LOG" || fail "eraser not removed"
if grep -q 'rm -f .*/ghostbuster-\(page\|global\).qmd' "$TEST_SSH_LOG"; then fail "good module removed"; fi
test "$(grep -c '/home/root/xovi/start' "$TEST_SSH_LOG")" -eq 2 || fail "xochitl not restarted after removal"
plain | grep -q '✘ Device & Document Settings.*removed' || fail "settings failure not reported"
plain | grep -q '✔ 5-Finger Force Clear Gesture' || fail "global not reported active"

# 3. Log unreadable -> install kept, check skipped with a notice
reset
GB_VERIFY_TIMEOUT=0 ./install.sh -y > "$tmp/result" || fail "unreadable log exited non-zero"
plain | grep -q "Could not read xochitl's log" || fail "missing log not reported"

# 4. A patched screen not loaded yet -> kept, marked as not checked
reset; processed $PAGE
./install.sh -y > "$tmp/result" || fail "partial log exited non-zero"
plain | grep -q 'Device & Document Settings.*not checked' || fail "unchecked module not reported"

# 5. QML messages mentioning a patched file are shown, not acted on
reset; processed $PAGE $SETTINGS
echo "qrc:/qml/device/view/navigator/Navigator.qml:42: TypeError: oops" >> "$TEST_JOURNAL"
./install.sh -y > "$tmp/result" || fail "qml warning exited non-zero"
plain | grep -q 'Navigator.qml:42: TypeError' || fail "qml warning not shown"

echo 'Installer tests: OK'
