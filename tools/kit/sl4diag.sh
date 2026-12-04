#!/bin/bash
# sl4diag.sh [--out DIR] [--stdout] [--since TIME] | --help — the Rane SL 4 diagnostic (docs/COMMUNITY-TESTING.md): one
# plain-text file, rane-sl4-diagnostic-<date>-<time>.txt, on the Desktop, for a tester to read and attach to
# a GitHub issue. Run by Diagnostico-Rane-SL4.command, and by the test kit (sl4kit.sh), from the download.
#
# It needs no sudo. It sends the box nothing but the queries `sl4panel status` makes (the driver's status,
# and the box's rate). It collects: macOS, Apple silicon or Intel, the Mac's model identifier; this driver's
# version and which of its files and of Rane's own SL 4 components are installed; for the SL 4 only (vendor
# 0x1cc5, product 0x000f or 0x0010): product ID, bcdDevice, strings, link speed and its interfaces; sl4panel
# status; whether coreaudiod runs the driver in a host process of its own; Serato DJ Pro's version; and the
# driver's log for the last 30 minutes, or since --since (subsystem com.rane.sl4 only).
# It never collects user or host names, anything from the home folder (paths become ~), serial numbers (the
# box's is only "RH.01.00" or "other"), other devices' names, network details, or any app's files.
#
#   --out DIR    write the file in DIR (default: the Desktop)
#   --stdout     print the report instead of writing a file
#   --since TIME the driver's log from TIME ("YYYY-MM-DD HH:MM:SS"), not the last 30 minutes
set -uo pipefail

# >>> ui-lang: copied verbatim into every end-user script; tools/check-package.sh compares each copy with
# tools/ui-lang.sh. UI_LANG is the first of the user's preferred languages (System Settings > General >
# Language & Region) that the installer has pages in: es for Spanish (es, es-ES, es-419...), en for English,
# and en if neither is in the list. Installer.app chooses the package's pages the same way, so the scripts
# and the installer always agree (docs/LOCALISATION.md, section 1).
# msg EN ES prints the message in that language, with a newline.
ui_lang() {
    local lang
    # defaults prints the list as "(", then one entry a line ('    "es-419",'), then ")": the entries in order.
    while read -r lang; do
        lang=${lang//[\",]/}
        case "$lang" in
            es | es-* | es_*) echo es; return ;;
            en | en-* | en_*) echo en; return ;;
        esac
    done < <(defaults read -g AppleLanguages 2>/dev/null | sed '1d;$d')
    echo en
}
UI_LANG=$(ui_lang)
msg() {
    if [ "$UI_LANG" = es ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi
}
# <<< ui-lang

OUTDIR="$HOME/Desktop"
TO_STDOUT=0
SINCE=
while [ $# -gt 0 ]; do
    case "$1" in
        --out) [ $# -ge 2 ] || { msg "sl4diag: --out needs a folder" "sl4diag: --out necesita una carpeta"; exit 2; }; OUTDIR=$2; shift ;;
        --stdout) TO_STDOUT=1 ;;
        --since) [ $# -ge 2 ] || { msg "sl4diag: --since needs a time" "sl4diag: --since necesita una hora"; exit 2; }; SINCE=$2; shift ;;
        --help | -h) sed -n '2,/^set -uo pipefail$/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) msg "usage: sl4diag.sh [--out DIR] [--stdout] [--since TIME] | --help" \
               "uso: sl4diag.sh [--out CARPETA] [--stdout] [--since HORA] | --help"; exit 2 ;;
    esac
    shift
done

TOOLS=/usr/local/bin
DRIVER=/Library/Audio/Plug-Ins/HAL/SL4Device.driver

# ---------------------------------------------------------------------------- the probes

probe_mac() {
    printf 'macos: %s (%s)\n' "$(sw_vers -productVersion 2>/dev/null)" "$(sw_vers -buildVersion 2>/dev/null)"
    if [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ]; then printf 'arch: Apple silicon\n'; else printf 'arch: Intel\n'; fi
    printf 'mac_model: %s\n' "$(sysctl -n hw.model 2>/dev/null)"
}

# This driver's files, and Rane's own SL 4 components (what the package's preinstall removes).
probe_installed() {
    local p
    if [ -f "$DRIVER/Contents/Info.plist" ]; then
        printf 'driver_installed: yes\ndriver_version: %s\n' "$(plutil -extract CFBundleVersion raw -o - "$DRIVER/Contents/Info.plist" 2>/dev/null)"
    else
        printf 'driver_installed: no\n'
    fi
    for p in "$DRIVER" "/Library/Frameworks/SL4Api.framework" "/Library/Extensions/SL4.10.9.kext" \
             "/Applications/SL 4 Control Panel.app" "$TOOLS"/sl4*; do
        [ -e "$p" ] && printf '  present: %s\n' "$p"
    done
    printf "Rane's own SL 4 components:\n"
    for p in "/Library/LaunchDaemons/com.rane.sl4.daemon.plist" "/Library/PrivilegedHelperTools/SL4SettingsService" \
             "/Library/PreferencePanes/SL 4 Audio Control Panel.prefPane"; do
        [ -e "$p" ] && printf '  present: %s\n' "$p"
    done
    return 0
}

# The SL 4 and its interfaces, from the USB registry (read only), the listed keys only. The serial becomes
# RH.01.00 or other.
probe_usb() {
    local cls
    for cls in IOUSBHostDevice IOUSBHostInterface; do
        ioreg -r -c "$cls" -l -w0 -d1 2>/dev/null | awk -v cls="$cls" '
            function flush() {
                if (vendor == 7365 && (product == 15 || product == 16)) { print "  " cls ":"; printf "%s", keep }
                vendor = 0; product = -1; keep = ""
            }
            /^\+-o / { flush(); next }
            {
                line = $0; sub(/^[ |]*/, "", line)
                if (line ~ /^"idVendor" = /) { vendor = line; sub(/.* = /, "", vendor) }
                if (line ~ /^"idProduct" = /) { product = line; sub(/.* = /, "", product) }
                if (line ~ /^"(kUSBSerialNumberString|USB Serial Number)" = /) {
                    v = line; sub(/^[^=]*= /, "", v)
                    line = substr(line, 1, index(line, "=") + 1) (v == "\"RH.01.00\"" ? "\"RH.01.00\"" : "\"other\"")
                }
                if (line ~ /^"(idVendor|idProduct|bcdDevice|kUSBProductString|USB Product Name|kUSBVendorString|USB Vendor Name|kUSBSerialNumberString|USB Serial Number|Device Speed|UsbLinkSpeed|bNumConfigurations|kUSBCurrentConfiguration|bInterfaceNumber|bAlternateSetting|bInterfaceClass|bInterfaceSubClass|bInterfaceProtocol|bNumEndpoints)" = /)
                    keep = keep "    " line "\n"
            }
            END { flush() }'
    done
    return 0
}

probe_panel() {
    if [ -x "$TOOLS/sl4panel" ]; then
        "$TOOLS/sl4panel" --version 2>&1
        "$TOOLS/sl4panel" status 2>&1 | sed -E -e 's/^(  Serial Number : )(RH\.01\.00|N\/A)$/\1\2/' -e t -e 's/^(  Serial Number : ).*/\1other/'
    else
        printf 'sl4panel: not installed\n'
    fi
    return 0
}

# SYS-04: whether coreaudiod runs the driver in a host process of its own.
probe_host() {
    if pgrep -f '^Core Audio Driver \(SL4Device\.driver\)$' >/dev/null 2>&1; then
        printf 'driver_host_process: yes\n'
    elif pgrep -f '^Core Audio Driver \(' >/dev/null 2>&1; then
        printf 'driver_host_process: no (other drivers have one)\n'
    else
        printf 'driver_host_process: none for any driver\n'
    fi
}

probe_serato() {
    local p="/Applications/Serato DJ Pro.app/Contents/Info.plist"
    if [ -f "$p" ]; then printf 'serato_dj_pro: %s\n' "$(plutil -extract CFBundleShortVersionString raw -o - "$p" 2>/dev/null)"
    else printf 'serato_dj_pro: not installed\n'; fi
}

probe_log() {
    local when=(--last 30m)
    [ -n "$SINCE" ] && when=(--start "$SINCE")
    /usr/bin/log show "${when[@]}" --style compact --predicate 'subsystem == "com.rane.sl4"' 2>/dev/null | tail -n 3000
}

# What must never reach the report: the home folder, user and host names, the Mac's serial and UUID.
private_strings() {
    printf '%s\n' "$(id -un)" "$(id -F 2>/dev/null)" "$(hostname)" "$(hostname -s)"
    id -F 2>/dev/null | tr ' ' '\n'
    scutil --get ComputerName 2>/dev/null
    scutil --get LocalHostName 2>/dev/null
    ioreg -rd1 -c IOPlatformExpertDevice 2>/dev/null | sed -nE 's/.*"IOPlatform(SerialNumber|UUID)" = "([^"]+)".*/\2/p'
}

# ---------------------------------------------------------------------------- the report

# Each word to keep out, as a sed pattern matching it as a whole word; the home folder and /Users/<name>
# become ~ first.
scrub() {
    local s pat args=()
    args+=(-e "s#$(printf '%s' "$HOME" | sed 's/[][\.*^$/#+?(){}|]/\\&/g')#~#g" -e 's#/Users/[^/ "]*#~#g')
    while IFS= read -r s; do
        [ ${#s} -ge 3 ] || continue
        pat=$(printf '%s' "$s" | sed 's/[][\.*^$/#+?(){}|]/\\&/g')
        args+=(-e "s#[[:<:]]${pat}[[:>:]]#<private>#g")
    done < <(private_strings | sort -u)
    sed -E "${args[@]}"
}

section() {   # <title> <probe>
    printf '\n== %s\n' "$1"
    "$2"
}

report() {
    printf 'Rane SL 4 diagnostic\ndate: %s\n' "$(date '+%Y-%m-%d %H:%M')"
    section "The Mac" probe_mac
    section "Installed" probe_installed
    section "The SL 4 on USB (registry)" probe_usb
    section "sl4panel" probe_panel
    section "The driver's host process" probe_host
    section "Serato DJ Pro" probe_serato
    section "The driver's log, ${SINCE:+since }${SINCE:-last 30 minutes}" probe_log
    printf '\n== end\n'
}

if [ $TO_STDOUT = 1 ]; then
    report | scrub
    exit 0
fi
mkdir -p "$OUTDIR" || exit 1
REPORT="$OUTDIR/rane-sl4-diagnostic-$(date '+%Y-%m-%d-%H%M%S').txt"
msg "Collecting the diagnostic (this takes a few seconds)..." "Recogiendo el diagnóstico (tarda unos segundos)..."
report | scrub > "$REPORT"
msg "Written: $REPORT" "Escrito: $REPORT"
exit 0
