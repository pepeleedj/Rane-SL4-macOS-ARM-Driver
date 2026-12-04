#!/bin/bash
# validate.sh [--package <pkg>] [--serato] [--no-physical] — a whole validation pass of this checkout on the
# box, in one terminal window with one sudo prompt (docs/TEST-DESIGN.md, goal 1a). Before running it: the box
# attached and the driver's package installed once, and the loopback cable in (see LOOPBACK below). It
# stops early, saying why, if the box isn't attached.
#   1. It captures the driver's log to disk with a periodic sync, from first to last.
#   2. The debug build: built and installed (checked against the build), then hwtest with the loopback at the
#      box's rate and at the other rate, and the extra checks below (stress, rate changes).
#   3. The release package: built by make package unless --package names one, installed, and checked
#      (pkgutil's version, the driver's "(release)" log line, every installed file against the payload).
#      Then the round-trip latency, and hwtest with the loopback and, unless --no-physical, the steps at the
#      box last, prompted inline.
#   4. With --serato, a step with Serato DJ Pro 2.5.5: open it, play, quit; the log must show the decks kept
#      off thru while it ran and back on thru about 1 s after it stopped.
#   5. The driver's log is checked, and one summary is printed: every step, each failure with its reason,
#      what wasn't tested and why, and the test configuration, ready to paste.
# Everything goes to build/validate-<date>-<time>/ too: this run's output, each step's, and the driver's log.
# Exit status: 0 = nothing failed, 1 = something failed, 2 = not run (the box or the driver isn't there).
set -u

# ============================================================================================================
# The device: everything here is particular to the SL 4. The rest of this file is the same in the SL 2, SL 3,
# SL 4 and Sixty-series drivers.
BOX="SL 4"                                   # the CoreAudio device's name, as the latency tools find it
SUBSYS=com.rane.sl4                          # the driver's os_log subsystem
DRIVER=SL4Device                             # the driver's binary: it logs "<DRIVER> <version> (release) ..."
BUNDLE=SL4Device.driver                      # its bundle, in /Library/Audio/Plug-Ins/HAL
PKG_ID=com.pepelee.ranesl4.driver            # the package's receipt
PKG_FILE=RaneSL4-macOS-Universal.pkg         # what make package builds into build/
USB_ID="7365 15 7365 16"                     # the box's USB vendor and product pairs, decimal (1CC5:000F, 1CC5:0010); any one
USB_FIRMWARE=bcdDevice                       # how its firmware shows: bcdDevice > 0, or "name" (a USB Product Name)
USB_BOOT_BCD="39168"                         # a bcdDevice meaning no firmware (an updater's), if not 0: 0x9900
TOOLS="panel apitest latency"                # make targets built first, before the pre-checks
PANEL=./sl4panel                             # the status tool (make panel): "Driver Build : release|DEBUG"
RATES="48000 96000"                          # the box's rates. The box chooses its rate (its SAMPLE RATE switch), so
                                             # setrate can't switch it: the other-rate pass is a SKIP, and hwtest's
                                             # steps at the box flip the switch
export SL_LOOP_CH=${SL_LOOP_CH:-9}           # the looped-back channel, for hwtest and the latency scripts: 9 = AUX L
LOOPBACK="a cable from AUX Out L to AUX In L (SL_LOOP_CH=$SL_LOOP_CH; AUX has no PHONO/CD switch)"
RTLAT_ARGS=($SL_LOOP_CH $SL_LOOP_CH 20 64)   # rtlat's out channel, in channel, clicks and IO buffer
RTLAT_REF="8.9 ms at 48 kHz (Deck 1), 7.2 ms at 96 kHz (AUX)"   # the round trip measured at that buffer, to compare with
PRE_CHECKS=()                                # commands run first; any failure stops the run (none for the SL 4)
EXTRA_CHECKS=()                              # commands, after the debug hwtest (none: its restarts and dptest are in hwtest)
UNPLUGGED_HOOK=""                            # run by hwtest while the box is unplugged (HWTEST_UNPLUGGED_HOOK)
SERATO="Serato DJ Pro"                       # the client's process name, for --serato ("" = no Serato step)
RESTORE="curl -fLo /tmp/$PKG_FILE https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/releases/latest/download/$PKG_FILE && sudo installer -pkg /tmp/$PKG_FILE -target /"
                                             # printed (never run) if anything fails: puts the released driver back
# ============================================================================================================

PACKAGE=""; SERATO_STEP=0; PHYSICAL=1
while [ $# -gt 0 ]; do
    case "$1" in
        --package) PACKAGE=${2:?--package needs a .pkg}; shift ;;
        --serato) [ -n "$SERATO" ] || { echo "not run: this device has no Serato step (SERATO is empty)"; exit 2; }
                  SERATO_STEP=1 ;;
        --no-physical) PHYSICAL=0 ;;
        *) echo "usage: tools/validate.sh [--package <pkg>] [--serato] [--no-physical]"; exit 2 ;;
    esac
    shift
done
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 2
[ -n "$PACKAGE" ] && PACKAGE=$(cd "$(dirname "$PACKAGE")" && pwd)/$(basename "$PACKAGE")
B=tools/latency/bin
VERSION=$(tr -d '[:space:]' < VERSION)

# ---------------------------------------------------------------------------------------------------- helpers

# The box on USB with its firmware running, from the USB registry, without the driver: by bcdDevice > 0, or
# (USB_FIRMWARE=name) by a USB Product Name, which only the firmware's descriptors carry; never with
# bcdDevice USB_BOOT_BCD (an updater). Any of USB_ID's vendor and product pairs.
on_usb() {
    ioreg -p IOUSB -l -w0 2>/dev/null | awk -v ids="$USB_ID" -v fw="$USB_FIRMWARE" -v boot="$USB_BOOT_BCD" '
        BEGIN { k = split(ids, w, /[ \t]+/); for (i = 1; i < k; i += 2) want[w[i] " " w[i + 1]] = 1 }
        /\+-o /{ v = 0; p = 0; b = -1; n = 0 }
        /"idVendor" = /{ v = $NF } /"idProduct" = /{ p = $NF } /"bcdDevice" = /{ b = $NF } /"USB Product Name" = /{ n = 1 }
        ((v " " p) in want) && (fw == "name" ? n : b > 0) && (boot == "" || b != boot + 0) { f = 1 } END { exit !f }'
}
connected() { "$PANEL" status 2>/dev/null | grep -q 'USB Connected : YES'; }
panel_field() { "$PANEL" status 2>/dev/null | sed -nE "s/^  $1 *: *//p" | head -1; }
wait_box() {   # up to 60 s for the driver to have the box again (after an install restarts coreaudiod)
    local t=0
    until connected; do sleep 1; t=$((t + 1)); [ $t -ge 60 ] && return 1; done
    sleep 2
}
now() { date '+%Y-%m-%d %H:%M:%S'; }
# One instruction for the person at the box, in the shared prompt format (TEST-DESIGN.md, goals 5 and 6).
act() { printf '>>> %s\n    (waits up to %s s for the change; %s)\n' "$2" "$3" "$1"; }

RESULTS=()    # "<PASS|FAIL|SKIP> US <step> US <detail>", in order: US (\x1f) can't be in a command, as | can
US=$'\x1f'
result() {
    RESULTS+=("$1$US$2$US${3:-}")
    printf '%-7s %s%s\n' "$1" "$2" "${3:+  ($3)}"
}
# <step> <command...>: run a step, its output shown and kept in the run folder; exit 0 PASS, 2 NOT RUN (SKIP),
# anything else FAIL. The detail is its last line that isn't PASS or FAIL.
NSTEP=0
step() {
    local name=$1; shift
    NSTEP=$((NSTEP + 1))
    local out; out="$RUN/$(printf '%02d' $NSTEP)-$(printf '%s' "$name" | tr -cs 'A-Za-z0-9' '-' | sed 's/-$//').txt"
    echo "--- $name"
    "$@" 2>&1 | tee "$out"
    local rc=${PIPESTATUS[0]}
    local detail; detail=$(grep -vE '^(PASS|FAIL)$' "$out" | grep -v '^ *$' | tail -1 | cut -c1-160)
    case $rc in
        0) result PASS "$name" "$detail" ;;
        2) result SKIP "$name" "not run: ${detail#not run: }" ;;
        *) result FAIL "$name" "$detail" ;;
    esac
    LAST_OUT=$out
    return $rc
}
# A hwtest run as a step: its counts as the detail, and its own results kept for the summary.
hwtest_step() {
    local label=$1; shift
    step "hwtest, $label" tools/hwtest.sh "$@"
    local rc=$?
    local counts; counts=$(grep -E '^[0-9]+ passed, [0-9]+ failed, [0-9]+ skipped' "$LAST_OUT" | tail -1)
    [ -n "$counts" ] && RESULTS[$((${#RESULTS[@]} - 1))]="$( [ $rc = 0 ] && echo PASS || { [ $rc = 2 ] && echo SKIP || echo FAIL; } )${US}hwtest, $label$US$counts"
    # Each test's result, before hwtest's own summary, for the summary's "not tested" (tests skipped in every run).
    awk -v run="$label" '/^== summary/{ exit } /^(PASS|FAIL|SKIP)  /{ s = $1; t = substr($0, 7); d = ""
        i = index(t, "  ("); if (i) { d = substr(t, i + 3); sub(/\)$/, "", d); t = substr(t, 1, i - 1) }
        print s "|" t "|" d "|" run }' "$LAST_OUT" >> "$RUN/hwtest-results.txt"
    grep -E '^Configuration: ' "$LAST_OUT" | tail -1 > "$RUN/configuration.txt.new" && [ -s "$RUN/configuration.txt.new" ] &&
        mv "$RUN/configuration.txt.new" "$RUN/configuration.txt"
    return $rc
}

# The driver's log, to disk, with a periodic sync, so a crash can't take the last seconds (goal 12).
capture_start() {
    /usr/bin/log stream --level debug --predicate "subsystem == \"$SUBSYS\"" > "$RUN/driver.log" 2>&1 </dev/null &
    CAPTURE_PID=$!
    ( while kill -0 $$ 2>/dev/null; do sync; sleep 1; done ) &
    SYNC_PID=$!
}
capture_stop() {
    [ -n "${CAPTURE_PID:-}" ] && { kill "$CAPTURE_PID" 2>/dev/null; wait "$CAPTURE_PID" 2>/dev/null; CAPTURE_PID=; }
    [ -n "${SYNC_PID:-}" ] && { kill "$SYNC_PID" 2>/dev/null; wait "$SYNC_PID" 2>/dev/null; SYNC_PID=; }
    sync
}
# The driver's messages since a time: "<time>  <text>", from the captured log.
log_since() {
    sed -E 's/\x1b\[[0-9;]*m//g' "$RUN/driver.log" | awk -v s="$1" '/\] \[/ && $0 ~ /^[0-9]/ {
        t = substr($1 " " $2, 1, 26); if (substr(t, 1, 19) < s) next; m = $0; sub(/.*\] \[[A-Z0-9]+\] /, "", m); print t "  " m }'
}

# The debug install: the installed binary is the build's, signatures stripped (install-*.sh signs it).
check_debug_install() {
    local inst="/Library/Audio/Plug-Ins/HAL/$BUNDLE/Contents/MacOS/$DRIVER"
    cp "$DRIVER" "$RUN/built.bin" && cp "$inst" "$RUN/installed.bin" || { echo "could not read $inst"; return 1; }
    codesign --remove-signature "$RUN/built.bin" 2>/dev/null; codesign --remove-signature "$RUN/installed.bin" 2>/dev/null
    if ! cmp -s "$RUN/built.bin" "$RUN/installed.bin"; then echo "the installed $DRIVER isn't this build"; return 1; fi
    rm -f "$RUN/built.bin" "$RUN/installed.bin"
    local b; b=$(panel_field 'Driver Build')
    [ "$b" = DEBUG ] || { echo "the panel says the driver is a $b build, not DEBUG"; return 1; }
    echo "the installed $DRIVER is this build (signatures stripped); the panel says DEBUG"
}
# The package install: pkgutil's version, the driver's "(release)" log line, and every file of the payload
# installed as it is in the package.
check_package_install() {
    local since=$1 v x n=0 bad=0 f
    v=$(pkgutil --pkg-info "$PKG_ID" 2>/dev/null | sed -n 's/^version: //p')
    [ "$v" = "$VERSION" ] || { echo "pkgutil says $PKG_ID is ${v:-not installed}, not $VERSION"; return 1; }
    log_since "$since" | grep -q "$DRIVER $VERSION (release) AudioServerPlugIn Initialized" ||
        { echo "no \"$DRIVER $VERSION (release) AudioServerPlugIn Initialized\" in the driver's log since the install"; return 1; }
    x="$RUN/payload"; rm -rf "$x"
    pkgutil --expand-full "$PKG" "$x" >/dev/null || { echo "could not expand $PKG"; return 1; }
    while IFS= read -r f; do
        n=$((n + 1))
        cmp -s "$f" "/${f#*/Payload/}" || { bad=$((bad + 1)); echo "differs or missing: /${f#*/Payload/}"; }
    done < <(find "$x" -path '*/Payload/*' -type f)
    rm -rf "$x"
    [ $n -gt 0 ] || { echo "the package's payload has no files"; return 1; }
    [ $bad = 0 ] || { echo "$bad of $n installed files differ from the package"; return 1; }
    echo "version $v; the driver logs $VERSION (release); all $n installed files are the package's"
}
# The round trip at one IO buffer: every click found, the mean shown beside the reference.
check_rtlat() {
    local out; out=$("$B/rtlat" "$BOX" "${RTLAT_ARGS[@]}" 2>&1); echo "$out" | tail -3
    echo "$out" | grep -oE '\([0-9]+/[0-9]+ clicks\)' | tail -1 | awk -F'[(/ ]' '{ exit !($2 > 0 && $2 == $3) }' ||
        { echo "not every click found"; return 1; }
    echo "$(echo "$out" | grep -oE 'DVS round trip est\. [0-9.]+ ms' | tail -1) (reference $RTLAT_REF)"
}
# The driver's log over the whole run: no broken data assumption, every stop with the box attached left nothing
# queued after its second abort (debug builds log it; a stop with the box gone may), and the replug routing times.
check_driver_log() {
    local L="$RUN/driver.log" n total bad r
    [ -s "$L" ] || { echo "the driver's log is empty"; return 1; }
    n=$(grep -c 'capture: assumption broken' "$L")
    [ "$n" = 0 ] || { echo "$n 'assumption broken' line(s)"; return 1; }
    read -r total bad < <(grep -E 'after the second abort|Streaming stopped|Streaming started' "$L" | awk '
        function settle(next_line) { if (pend == "") return; if (pend > 0 && next_line !~ /Streaming stopped \(box disconnected\)/) bad++; pend = "" }
        /after the second abort/ { settle(""); match($0, /DBG stop: [0-9]+ transfer/); pend = substr($0, RSTART + 10, RLENGTH - 19) + 0; total++; next }
        { settle($0) } END { settle(""); print total + 0, bad + 0 }')
    [ "$bad" = 0 ] || { echo "$bad of $total stops left a transfer queued with the box attached"; return 1; }
    r=$(grep -oE 'routed [0-9]+ ms after the box appeared' "$L" | sed 's/routed //; s/ after the box appeared//' | tr '\n' ' ')
    echo "no broken assumption; $total debug stops checked, none left a transfer with the box attached; replug routing: ${r:-none logged}"
}
# Serato DJ Pro 2.5.5: opened, played and quit by the person; then the log over that time must show the decks
# kept off thru while it streamed (no restore before its last stop) and one restore about 1 s after that stop.
check_serato() {
    local t0 t1 w=0 lines last_stop restores
    act client.serato "Open $SERATO with the decks in REL, play timecode for a few seconds, then quit $SERATO." 900
    until pgrep -x "$SERATO" >/dev/null; do sleep 1; w=$((w + 1)); [ $w -ge 900 ] && { echo "not run: $SERATO wasn't opened within 900 s"; return 2; }; done
    t0=$(now); echo "    $SERATO is running; waiting for it to quit"
    w=0
    while pgrep -x "$SERATO" >/dev/null; do sleep 1; w=$((w + 1)); [ $w -ge 1800 ] && { echo "not run: $SERATO still running after 30 min"; return 2; }; done
    sleep 3; t1=$(now)
    lines=$(log_since "$t0" | grep -E 'Streaming started|Streaming stopped|Analogue thru restored')
    echo "$lines" | grep -q 'Streaming started' || { echo "no stream started while $SERATO ran"; return 1; }
    last_stop=$(echo "$lines" | grep 'Streaming stopped' | tail -1 | cut -c1-23)
    restores=$(echo "$lines" | awk -v s="$last_stop" '/Analogue thru restored/{ t = substr($0, 1, 23); if (t < s) b++; else a++ } END { print b + 0, a + 0 }')
    set -- $restores
    [ "$1" = 0 ] || { echo "$1 thru restore(s) while $SERATO was streaming"; return 1; }
    [ "$2" = 1 ] || { echo "$2 thru restore(s) after its last stop, not 1"; return 1; }
    echo "decks kept off thru while $SERATO ran; thru restored once after it stopped ($(echo "$lines" | tail -2 | cut -c12-23 | tr '\n' ' '))"
}

# ------------------------------------------------------------------------------------------- before anything

# The box and the installed driver, or nothing to do (no sudo prompt yet).
if ! on_usb; then
    echo "not run: no $BOX on USB with its firmware running (connect it; a box in its bootloader needs its firmware first)"
    exit 2
fi
if [ ! -d "/Library/Audio/Plug-Ins/HAL/$BUNDLE" ]; then
    echo "not run: no $BUNDLE installed: install the driver's package once first (make install replaces its binary)"
    exit 2
fi
[ -z "$PACKAGE" ] || [ -f "$PACKAGE" ] || { echo "not run: no package at $PACKAGE"; exit 2; }

RUN="$ROOT/build/validate-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RUN"
exec > >(tee "$RUN/validate.txt") 2>&1
echo "$BOX validation, $(date); this checkout at $(git rev-parse --short HEAD 2>/dev/null)$(git diff --quiet 2>/dev/null || echo ' (with local changes)'), version $VERSION"
echo "Assumes $LOOPBACK. Run folder: $RUN"

# One sudo prompt, kept alive for the run, and dropped at the end.
sudo -v || { echo "not run: sudo is needed to install the driver"; exit 2; }
( while kill -0 $$ 2>/dev/null; do sudo -n true 2>/dev/null; sleep 30; done ) &
SUDO_PID=$!
ORIG_RATE=""
cleanup() {
    [ -n "$ORIG_RATE" ] && "$B/setrate" "$BOX" "$ORIG_RATE" >/dev/null 2>&1
    capture_stop
    kill "$SUDO_PID" 2>/dev/null; wait "$SUDO_PID" 2>/dev/null; sudo -k
}
trap cleanup EXIT
capture_start

# The tools the steps use, then the pre-checks, if the device has any: each must pass, or nothing else runs.
build_tools() { make $TOOLS && echo "make $TOOLS: built"; }
step "tools built" build_tools || STOPPED=1
for c in "${PRE_CHECKS[@]+"${PRE_CHECKS[@]}"}"; do
    [ -n "${STOPPED:-}" ] && break
    step "pre-check: $c" bash -c "$c" || { echo "stopping: a pre-check didn't pass"; STOPPED=1; break; }
done

if [ -z "${STOPPED:-}" ]; then
    echo
    echo "== 1. the debug build"
    if step "debug build installed" bash -c "make install DEBUG=1" && wait_box; then
        step "debug install checked" check_debug_install
        ORIG_RATE=$("$B/setrate" "$BOX" 2>/dev/null | grep -oE '[0-9]{5,6}' | head -1)
        hwtest_step "debug build, ${ORIG_RATE:-?} Hz" --loopback --no-physical
        for c in "${EXTRA_CHECKS[@]+"${EXTRA_CHECKS[@]}"}"; do step "$c" bash -c "$c"; done
        # The other rate: the same hwtest pass there, then the rate put back.
        other=$(for r in $RATES; do [ "$r" != "$ORIG_RATE" ] && echo "$r"; done | head -1)
        if [ "$(echo $RATES | wc -w | tr -d ' ')" = 1 ]; then
            echo "(the box has one rate, $RATES Hz: no other-rate pass)"
        elif [ -n "$other" ] && "$B/setrate" "$BOX" "$other" >/dev/null 2>&1; then
            hwtest_step "debug build, $other Hz" --loopback --no-physical
            "$B/setrate" "$BOX" "$ORIG_RATE" >/dev/null 2>&1
        else
            result SKIP "hwtest, debug build, the other rate" "could not set the other rate"
        fi
    else
        result FAIL "debug build installed" "the box didn't come back within 60 s of the install"
    fi

    echo
    echo "== 2. the release package"
    PKG=${PACKAGE:-$ROOT/build/$PKG_FILE}
    [ -n "$PACKAGE" ] || step "package built" make package
    if [ -f "$PKG" ]; then
        since=$(now)
        if step "package installed" sudo installer -pkg "$PKG" -target / && wait_box; then
            step "package install checked" check_package_install "$since"
            step "round trip (${RTLAT_ARGS[*]})" check_rtlat
            if [ $PHYSICAL = 1 ]; then
                export HWTEST_UNPLUGGED_HOOK="$UNPLUGGED_HOOK"
                hwtest_step "release package" --loopback
            else
                hwtest_step "release package" --loopback --no-physical
            fi
            if [ $SERATO_STEP = 1 ]; then
                echo
                echo "== 3. $SERATO"
                step "$SERATO: thru kept while it runs, back after it quits" check_serato
            fi
        else
            result FAIL "package installed" "the install failed, or the box didn't come back within 60 s"
        fi
    else
        result FAIL "package" "no package at $PKG"
    fi
fi

# --------------------------------------------------------------------------------------------------- the end

capture_stop
echo
step "driver log checked" check_driver_log

echo
echo "== validate summary"
pass=0; fail=0; skip=0
for r in "${RESULTS[@]}"; do
    IFS=$US read -r s name detail <<< "$r"
    printf '%-4s  %s%s\n' "$s" "$name" "${detail:+: $detail}"
    case $s in PASS) pass=$((pass + 1)) ;; FAIL) fail=$((fail + 1)) ;; *) skip=$((skip + 1)) ;; esac
done
echo
echo "$pass passed, $fail failed, $skip not run (steps; hwtest's own counts are on its lines)."
H="$RUN/hwtest-results.txt"
if [ $fail -gt 0 ] || grep -q '^FAIL|' "$H" 2>/dev/null; then
    echo "Failed:"
    for r in "${RESULTS[@]}"; do IFS=$US read -r s name detail <<< "$r"; [ "$s" = FAIL ] && echo "  $name: $detail"; done
    [ -f "$H" ] && awk -F'|' '$1 == "FAIL" { print "  hwtest (" $4 "), " $2 ": " $3 }' "$H"
fi
# Not tested: steps that didn't run, and hwtest's tests that were skipped in every run that had them.
nt=$( { for r in "${RESULTS[@]}"; do IFS=$US read -r s name detail <<< "$r"; [ "$s" = SKIP ] && echo "  $name: $detail"; done
        [ -f "$H" ] && awk -F'|' '{ seen[$2] = 1; if ($1 != "SKIP") ran[$2] = 1
                else if (!index(why[$2], $3)) why[$2] = why[$2] (why[$2] == "" ? "" : "; ") $3 }
            END { for (t in seen) if (!ran[t]) print "  " t ": " why[t] }' "$H" | sort; } )
if [ -z "$SERATO" ]; then nt="$nt
  Serato: no Serato step for this device"
elif [ $SERATO_STEP = 0 ]; then nt="$nt
  $SERATO: no --serato"; fi
[ -n "$nt" ] && { echo "Not tested:"; echo "$nt" | grep -v '^$'; }
cat "$RUN/configuration.txt" 2>/dev/null || echo "Configuration: $BOX (no hwtest ran)"
echo "Driver log: $RUN/driver.log"
echo "Run folder: $RUN"
if [ $fail = 0 ] && ! grep -q '^FAIL|' "$H" 2>/dev/null; then echo "PASS"; exit 0; fi
[ -n "$RESTORE" ] && echo "To put the released driver back: $RESTORE"
echo "FAIL"; exit 1
