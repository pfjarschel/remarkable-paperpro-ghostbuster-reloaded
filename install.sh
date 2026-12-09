#!/bin/bash
set -e

# ANSI Color codes
BOLD="\033[1m"
GREEN="\033[0;32m"
YELLOW="\033[1;33m"
CYAN="\033[0;36m"
DIM="\033[2m"
RESET="\033[0m"

TARGET_IP="10.11.99.1"
AUTO_YES=false

# Parse arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        -y|--yes)
            AUTO_YES=true
            shift
            ;;
        *)
            TARGET_IP="$1"
            shift
            ;;
    esac
done

TARGET_USER="root"
SSH_TARGET="${TARGET_USER}@${TARGET_IP}"
REMOTE_DEST="/home/root/xovi/exthome/qt-resource-rebuilder"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIST_DIR="${SCRIPT_DIR}/dist"
SRC_DIR="${SCRIPT_DIR}/src"

# How long to wait for xochitl to apply the patches after a restart
VERIFY_TIMEOUT="${GB_VERIFY_TIMEOUT:-45}"
VERIFY_SETTLE="${GB_VERIFY_SETTLE:-5}"

MODULES=(page settings eraser global)
module_name() {
    case "$1" in
        page)     echo "Page Turns & Folder Navigation" ;;
        settings) echo "Device & Document Settings Open & Close" ;;
        eraser)   echo "Stylus Eraser Auto-Clear" ;;
        global)   echo "5-Finger Force Clear Gesture" ;;
    esac
}

echo -e "${BOLD}${CYAN}======================================================${RESET}"
echo -e "${BOLD}${CYAN}   reMarkable Paper Pro - GhostBuster Installer       ${RESET}"
echo -e "${BOLD}${CYAN}======================================================${RESET}"
echo -e "Target device: ${BOLD}${SSH_TARGET}${RESET}"
echo ""

# Check SSH connection
echo -e "${BOLD}[1/5] Checking connection to reMarkable tablet...${RESET}"
if ! ssh -n -o ConnectTimeout=5 -o BatchMode=yes "${SSH_TARGET}" "true" 2>/dev/null; then
    echo -e "${YELLOW}ERROR: Unable to connect to ${SSH_TARGET} via SSH.${RESET}"
    echo "Please ensure your tablet is connected via USB or Wi-Fi and SSH keys are setup."
    echo "Usage: ./install.sh [device-ip] [-y|--yes]"
    exit 1
fi
echo -e "      ${GREEN}Connected successfully!${RESET}"

# Firmware is informational only: the patches are not tied to a version.
# Compatibility is checked on the device after installing (step 5).
FIRMWARE="$(ssh -n "${SSH_TARGET}" '. /etc/os-release 2>/dev/null; printf "%s" "$IMG_VERSION"' || true)"
echo -e "      Firmware: ${BOLD}${FIRMWARE:-unknown}${RESET}"

# Check if qt-resource-rebuilder directory exists
echo -e "${BOLD}[2/5] Verifying XOVI / qt-resource-rebuilder setup...${RESET}"
if ! ssh -n "${SSH_TARGET}" "[ -d ${REMOTE_DEST} ]"; then
    echo -e "${YELLOW}ERROR: ${REMOTE_DEST} does not exist on the device.${RESET}"
    echo "Please make sure XOVI and qt-resource-rebuilder are installed first."
    echo "See README.md for prerequisites."
    exit 1
fi
echo -e "      ${GREEN}qt-resource-rebuilder directory found!${RESET}"
echo ""

# Module Selection
echo -e "${BOLD}[3/5] Module Configuration${RESET}"
echo -e "${DIM}GhostBuster is modular. Most users only need the Page and Settings"
echo -e "modules to completely eliminate ghosting in daily use.${RESET}"
echo ""

INSTALL_PAGE=true
INSTALL_SETTINGS=true
INSTALL_ERASER=false
INSTALL_GLOBAL=false

if [ "$AUTO_YES" = true ]; then
    echo "Auto-mode: Installing recommended defaults (Page + Settings)."
else
    # 1. Page module
    echo -e "${BOLD}1. Page Turns & Navigation Auto-Clear${RESET}"
    echo -e "   Waits until views finish rendering before refreshing on page turns,"
    echo -e "   hyperlink jumps, and library folder navigation."
    echo -e "   ${GREEN}(Recommended)${RESET}"
    read -rp "   Install Page Turn module? [Y/n]: " ans_page
    if [[ "$ans_page" =~ ^[Nn]$ ]]; then
        INSTALL_PAGE=false
    fi
    echo ""

    # 2. Settings module
    echo -e "${BOLD}2. Settings Menu Auto-Clear${RESET}"
    echo -e "   Debounces the refresh by 400ms when opening and closing device"
    echo -e "   Settings and document settings (PDF/notebook/ebook)."
    echo -e "   ${GREEN}(Recommended)${RESET}"
    read -rp "   Install Settings module? [Y/n]: " ans_settings
    if [[ "$ans_settings" =~ ^[Nn]$ ]]; then
        INSTALL_SETTINGS=false
    fi
    echo ""

    # 3. Eraser module
    echo -e "${BOLD}3. Stylus Eraser Auto-Clear${RESET}"
    echo -e "   Triggers a full hardware refresh ~400ms after lifting the eraser."
    echo -e "   Usually unnecessary for light note-taking, but recommended if you"
    echo -e "   notice persistent green/black ghosting when erasing strokes."
    echo -e "   ${DIM}(Optional - default disabled)${RESET}"
    read -rp "   Install Stylus Eraser module? [y/N]: " ans_eraser
    if [[ "$ans_eraser" =~ ^[Yy]$ ]]; then
        INSTALL_ERASER=true
    fi
    echo ""

    # 4. Global 5-finger gesture
    echo -e "${BOLD}4. System-Wide 5-Finger Force Clear Gesture${RESET}"
    echo -e "   Enables a 5-finger screen tap gesture anywhere (Library, Documents,"
    echo -e "   Settings) for an immediate full hardware clear without breaking touch."
    echo -e "   Not usually needed with auto-clears, but great as an on-demand fallback."
    echo -e "   ${DIM}(Optional - default disabled)${RESET}"
    read -rp "   Install 5-Finger Gesture module? [y/N]: " ans_global
    if [[ "$ans_global" =~ ^[Yy]$ ]]; then
        INSTALL_GLOBAL=true
    fi
    echo ""
fi

SELECTED=()
for mod in "${MODULES[@]}"; do
    var="INSTALL_$(echo "$mod" | tr '[:lower:]' '[:upper:]')"
    if [ "${!var}" = true ]; then SELECTED+=("$mod"); fi
done

# Prepare files to copy
TEMP_DEPLOY="$(mktemp -d)"
trap 'rm -rf "${TEMP_DEPLOY}"' EXIT
for mod in "${SELECTED[@]}"; do
    cp "${DIST_DIR}/ghostbuster-${mod}.qmd" "${TEMP_DEPLOY}/"
done

# Deploy and restart
echo -e "${BOLD}[4/5] Deploying and restarting xochitl...${RESET}"
# Clean up previous GhostBuster extensions on device so unselected modules are removed
ssh -n "${SSH_TARGET}" "rm -f ${REMOTE_DEST}/ghostbuster-*.qmd"
if [ "${#SELECTED[@]}" -gt 0 ]; then
    scp "${TEMP_DEPLOY}"/*.qmd "${SSH_TARGET}:${REMOTE_DEST}/"
    echo -e "      ${GREEN}Deployed ${#SELECTED[@]} module(s) successfully!${RESET}"
else
    echo -e "      ${YELLOW}No modules selected. All GhostBuster extensions removed.${RESET}"
fi
RESTART_TIME="$(ssh -n "${SSH_TARGET}" "date +%s")"
ssh -n "${SSH_TARGET}" "/home/root/xovi/start"
echo -e "      ${GREEN}xochitl restarted!${RESET}"

# Verify on the device: qmldiff logs every patch it cannot apply, and leaves that
# QML file stock. Find which modules failed on this firmware and remove them.
FAILED=()
UNCHECKED=()
QML_WARNINGS=""
VERIFIED=false

fetch_log() {
    ssh -n "${SSH_TARGET}" "journalctl -u xochitl --since @${RESTART_TIME} --no-pager -o cat 2>/dev/null" || true
}

# QML files a module patches, from its readable source (e.g. qml/device/view/settings/Settings.qml)
module_files() {
    grep -E '^AFFECT ' "${SRC_DIR}/ghostbuster-$1.qmd" | awk '{ sub(/^\//, "", $2); print $2 }'
}

if [ "${#SELECTED[@]}" -gt 0 ]; then
    echo -e "${BOLD}[5/5] Checking the patches on this firmware...${RESET}"
    LOG=""
    waited=0
    while [ "$waited" -lt "$VERIFY_TIMEOUT" ]; do
        LOG="$(fetch_log)"
        if grep -q '\[qmldiff\]: Processing file' <<< "$LOG"; then
            sleep "$VERIFY_SETTLE"
            LOG="$(fetch_log)"
            VERIFIED=true
            break
        fi
        sleep 3
        waited=$((waited + 3))
    done

    if [ "$VERIFIED" = true ]; then
        # QML files qmldiff failed to patch: the "Processing file" line right before each error
        FAILED_FILES="$(awk '
            /\[qmldiff\]: Processing file / { f = $0; sub(/.*Processing file /, "", f); sub(/\.\.\.$/, "", f) }
            /\[qmldiff\]: Error while processing file tree/ { print f }
        ' <<< "$LOG")"
        PROCESSED_FILES="$(sed -n 's/.*\[qmldiff\]: Processing file \(.*\)\.\.\.$/\1/p' <<< "$LOG")"

        for mod in "${SELECTED[@]}"; do
            failed=false
            seen=false
            # The module file itself could not be loaded (e.g. a name missing from this firmware)
            if grep -q "\[qmldiff\]: Failed to load file .*ghostbuster-${mod}\.qmd" <<< "$LOG"; then
                failed=true
            fi
            while read -r qml; do
                if [ -z "$qml" ]; then continue; fi
                if grep -qF "$qml" <<< "$FAILED_FILES"; then failed=true; fi
                if grep -qF "$qml" <<< "$PROCESSED_FILES"; then seen=true; fi
                warn="$(grep -F "$qml" <<< "$LOG" | grep -v '\[qmldiff\]' | head -3 | sed 's/^/    /' || true)"
                if [ -n "$warn" ]; then
                    QML_WARNINGS+="  $(module_name "$mod"):"$'\n'"${warn}"$'\n'
                fi
            done < <(module_files "$mod")

            if [ "$failed" = true ]; then
                FAILED+=("$mod")
            elif [ "$seen" = false ]; then
                UNCHECKED+=("$mod")
            fi
        done

        if [ "${#FAILED[@]}" -gt 0 ]; then
            echo -e "      ${YELLOW}Some modules do not match this firmware; removing them:${RESET}"
            for mod in "${FAILED[@]}"; do
                echo -e "        ✘ $(module_name "$mod")"
                ssh -n "${SSH_TARGET}" "rm -f ${REMOTE_DEST}/ghostbuster-${mod}.qmd"
            done
            ssh -n "${SSH_TARGET}" "/home/root/xovi/start"
            echo -e "      ${GREEN}xochitl restarted without them.${RESET}"
        else
            echo -e "      ${GREEN}All patches applied cleanly.${RESET}"
        fi
    else
        echo -e "      ${YELLOW}Could not read xochitl's log; skipping the automatic check.${RESET}"
        echo -e "      ${DIM}If something looks wrong, run ./uninstall.sh to restore stock behavior.${RESET}"
    fi
fi

is_failed() { local m; for m in "${FAILED[@]}"; do [ "$m" = "$1" ] && return 0; done; return 1; }
is_unchecked() { local m; for m in "${UNCHECKED[@]}"; do [ "$m" = "$1" ] && return 0; done; return 1; }

echo ""
echo -e "${BOLD}${CYAN}======================================================${RESET}"
echo -e "${BOLD}${GREEN}  Installation Complete! 🎉${RESET}"
echo -e "${BOLD}${CYAN}======================================================${RESET}"
echo "Active configuration:"
ACTIVE=0
for mod in "${SELECTED[@]}"; do
    if is_failed "$mod"; then
        echo -e "  ${YELLOW}✘${RESET} $(module_name "$mod") ${DIM}(not compatible with firmware ${FIRMWARE:-unknown}; removed)${RESET}"
    elif is_unchecked "$mod"; then
        echo -e "  ${GREEN}✔${RESET} $(module_name "$mod") ${DIM}(not checked: screen not loaded yet)${RESET}"
        ACTIVE=$((ACTIVE + 1))
    else
        echo -e "  ${GREEN}✔${RESET} $(module_name "$mod")"
        ACTIVE=$((ACTIVE + 1))
    fi
done
if [ "$ACTIVE" -eq 0 ]; then echo -e "  ${YELLOW}(All modules disabled / stock behavior)${RESET}"; fi
echo -e "${BOLD}${CYAN}======================================================${RESET}"

if [ -n "$QML_WARNINGS" ]; then
    echo ""
    echo -e "${YELLOW}xochitl logged QML messages for patched screens. They may be harmless"
    echo -e "(stock firmware logs some too), but if a screen misbehaves, reinstall"
    echo -e "without that module and please open an issue with these lines:${RESET}"
    printf '%s' "$QML_WARNINGS"
fi
