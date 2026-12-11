#!/bin/bash
# validate.sh [--package <pkg>] [--serato] [--no-physical] — a whole validation pass of this checkout on the
# box, in one terminal window with one sudo prompt (docs/TEST-DESIGN.md, goal 1a). Before running it: the box
# attached and the driver's package installed once. It stops early, saying why, if the box isn't attached.
#   0. A prologue: the setup (LOOPBACK below) and when the person is needed (after AT_BOX_AFTER_MIN min, for
#      AT_BOX_FOR_MIN, of RUN_MIN in all: minutes from a measured run, if any, rounded as docs/PHRASES.md
#      says), confirmed with Return, then the one sudo prompt. Once the tools are built, hwtest checks the
#      setup (hwtest.sh --check-setup): what the box reports of it, and the loop's gain while a tone plays
#      (no cable, or a preamp in the loop); anything wrong is said as an instruction and measured again
#      until it's right.
#   1. It captures the driver's log to disk with a periodic sync, from first to last.
#   2. The debug build: built and installed (checked against the build), then hwtest with the loopback (it
#      runs its rate-dependent tests at each of the box's rates itself), and the extra checks below.
#   3. The release package: built by make package unless --package names one, installed, and checked
#      (pkgutil's version, the driver's "(release)" log line, every installed file against the payload).
#      Then the round-trip latency, and hwtest with the loopback and, unless --no-physical, the steps at the
#      box last, prompted inline.
#   4. With --serato, a step with Serato DJ Pro 2.5.5 (its copy found by bundle ID, whatever its name): open it,
#      play, quit; the log must show the decks kept off thru while it ran and back on thru about 1 s after it
#      stopped. The result names the copy that ran, with a note if it wasn't 2.5.5.
#   5. The driver's log is checked, and one summary is printed: every step, each failure with its reason,
#      what wasn't tested and why, and the test configuration, ready to paste.
# Each step is a phase, lettered in order: its line, `--- Phase M. HH:MM:SS <name>`, gives its letter and the
# time it started, so the times above can be measured again. hwtest's own steps are numbered, on indented
# dividers (`  == Step N. ...`).
# Everything goes to build/validate-<date>-<time>/ too: this run's output, each step's (numbered, for sorting),
# the driver's log, and timings.txt: each phase, the steps at the box, the Serato step and the whole run (with
# hwtest's own, hwtest-timings.txt), which the summary's last block sets against the times above
# (tools/timings.sh --compare), with the lines to paste where they are not yet timed or off by a quarter.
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
USB_ID="7365 15"                             # the box's USB vendor and product pairs, decimal (1CC5:000F). Not its
                                             # alternate, 0010 (after command 0x1a): the driver doesn't open it, so a box
                                             # at 0010 isn't one the run can test
USB_FIRMWARE=bcdDevice                       # how its firmware shows: bcdDevice > 0, or "name" (a USB Product Name)
USB_BOOT_BCD="39168"                         # a bcdDevice meaning no firmware (an updater's), if not 0: 0x9900
TOOLS="panel apitest latency flash"          # make targets built first, before the pre-checks
PANEL=./sl4panel                             # the status tool (make panel): "Driver Build : release|DEBUG"
export SL_LOOP_CH=${SL_LOOP_CH:-1}           # the looped-back channel, for hwtest and the latency scripts: 1 = Deck 1 L
LOOPBACK="a cable from Deck 1's output L to Deck 1's input L, with Deck 1's PHONO / CD switch on CD"   # for the prologue
# When the person is needed, in minutes from the run's start. Not yet timed with hwtest's shared body, which runs
# the rate-dependent tests at both rates (once more after the SAMPLE RATE switch is set at the box). Measured in
# build/validate-20261211-131157 (SL 4, from 96 kHz, 2026-12-11): the steps at the box from 9.4 min, for 1.9 min,
# and the whole run 16.1 min, without the wait for someone to reach the box (7 s). The prologue rounds them
# (about_min); "": not yet timed.
AT_BOX_AFTER_MIN=9.4
AT_BOX_FOR_MIN=1.9
RUN_MIN=16.1
RTLAT_ARGS=($SL_LOOP_CH $SL_LOOP_CH 20 64)   # rtlat's out channel, in channel, clicks and IO buffer
RTLAT_REF="8.9 ms at 48 kHz (Deck 1), 7.2 ms at 96 kHz (AUX)"   # the round trip measured at that buffer, to compare with
PRE_CHECKS=()                                # commands run first; any failure stops the run (none for the SL 4)
EXTRA_CHECKS=()                              # commands, after the debug hwtest (none for the SL 4: its chrec check is
                                             # hwtest's "channels")
SERATO="Serato DJ Pro"                       # the client's process name, for --serato ("" = no Serato step)
RESTORE="curl -fLo /tmp/$PKG_FILE https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/releases/latest/download/$PKG_FILE && sudo installer -pkg /tmp/$PKG_FILE -target / && { sudo killall -9 AirPlayXPCHelper 2>/dev/null || true; }"
                                             # printed (never run) if anything fails: puts the released driver back
                                             # (its postinstall, before 1.4.2, restarts coreaudiod but not AirPlayXPCHelper)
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
# The driver's log lines the checks look for (LOG_*), as hwtest's device block declares them, so they are declared
# once; "" where the driver doesn't log one.
eval "$(sed -n '/^# =====/,/^# =====/p' "$ROOT/tools/hwtest.sh" | grep -E '^LOG_[A-Z_]+=')"
: "${LOG_ASSUMPTION?the device block of tools/hwtest.sh sets no LOG_ASSUMPTION}" "${LOG_ROUTED?the device block of tools/hwtest.sh sets no LOG_ROUTED}"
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
# A time in minutes (decimals allowed) as docs/PHRASES.md section 2 gives it: "about <N> min", rounded to the
# nearest, or "about <N> s" under 2 min.
about_min() { "$ROOT/tools/timings.sh" --about "$1"; }

RESULTS=()    # "<PASS|FAIL|SKIP> US <step> US <detail>", in order: US (\x1f) can't be in a command, as | can
US=$'\x1f'
result() {
    RESULTS+=("$1$US$2$US${3:-}")
    printf '%-7s %s%s\n' "$1" "$2" "${3:+  ($3)}" | wrap
}
# wrap: standard input's lines, each broken at spaces to at most 120 columns, the rest of it on lines indented 6
# spaces; a word longer than that stays whole. So a step's detail is printed whole, a path in it included.
wrap() {
    awk '{ n = split($0, a, / /); line = a[1]
           for (i = 2; i <= n; i++) if (length(line) + 1 + length(a[i]) > 120 && line !~ /^ *$/) { print line; line = "      " a[i] } else line = line " " a[i]
           print line }'
}
# The letter of phase <n>: A to Z, then AA, AB, ...
phase_letter() {
    local n=$1 s=""
    while [ "$n" -gt 0 ]; do
        n=$((n - 1)); s=$(printf "\\$(printf '%03o' $((65 + n % 26)))")$s; n=$((n / 26))
    done
    printf '%s' "$s"
}
# <step> <command...>: run a step, its output shown and kept in the run folder; exit 0 PASS, 2 NOT RUN (SKIP),
# anything else FAIL. The detail is its last line that isn't PASS or FAIL. Its first line gives its phase
# letter and the time it started; its file in the run folder keeps the number, so the files sort in order.
NSTEP=0
step() {
    local name=$1; shift
    local t0; t0=$(date +%s)
    NSTEP=$((NSTEP + 1))
    local out; out="$RUN/$(printf '%02d' $NSTEP)-$(printf '%s' "$name" | tr -cs 'A-Za-z0-9' '-' | sed 's/-$//').txt"
    echo "--- Phase $(phase_letter $NSTEP). $(date '+%H:%M:%S') $name"
    "$@" 2>&1 | tee "$out"
    local rc=${PIPESTATUS[0]}
    local t1; t1=$(date +%s)
    tm "phase $(phase_letter $NSTEP) $(clock "$t0") $(clock "$t1") $((t1 - t0)) $name"
    local detail; detail=$(grep -vE '^(PASS|FAIL)$' "$out" | grep -v '^ *$' | tail -1)
    case $rc in
        0) result PASS "$name" "$detail" ;;
        2) result SKIP "$name" "not run: ${detail#not run: }" ;;
        *) result FAIL "$name" "$detail" ;;
    esac
    LAST_OUT=$out
    return $rc
}
# The run's timings (timings.txt, `key value` lines, read by tools/timings.sh): a time as HH:MM:SS, then
# seconds since the run's start.
tm() { echo "$*" >> "$RUN/timings.txt"; }
clock() { date -r "$1" +%H:%M:%S; }   # <seconds since 1970>: HH:MM:SS
# The last hwtest run's steps at the box (from its hwtest-timings.txt, in seconds since 1970), in this run's: its
# first prompt there, the first change made there (where the steps start), and the end of the last one. When
# nobody came, at_box_nobody: that first prompt, the seconds from it to hwtest's end (the steps at the box are
# its last, so all of it was the wait), and hwtest's stated wait (HWTEST_GATE_WAIT, 900 s unless set).
at_box_times() {
    [ -f "$RUN/hwtest-timings.txt" ] || { tm "at_box_none no hwtest timings"; return; }
    awk -v t0="$RUN_T0" -v gate="${HWTEST_GATE_WAIT:-900}" '/^hwtest_start /{ p = ""; s = ""; e = ""; k = 0; pt = ""; pe = ""; he = "" }
        /^at_box_prompt /{ p = $2 " " $3 - t0; pt = $2; pe = $3 } /^at_box_start /{ s = $2 " " $3 - t0 } /^at_box_end /{ e = $2 " " $3 - t0 }
        /^at_box_skipped/{ k = 1 } /^hwtest_end /{ he = $3 }
        END { if (k && pe != "" && he != "") print "at_box_nobody " pt " " pe - t0 " " he - pe " " gate
              else if (k) print "at_box_none nobody at the box"
              else if (s != "" && e != "") print (p != "" ? "at_box_prompt " p "\n" : "") "at_box_start " s "\nat_box_end " e
              else print "at_box_none the steps at the box did not finish" }' "$RUN/hwtest-timings.txt" >> "$RUN/timings.txt"
}
# A hwtest run as a step: its counts as the detail, and its own results kept for the summary. Its timings go
# to the run folder, under its label.
hwtest_step() {
    local label=$1; shift
    HWTEST_TIMINGS="$RUN/hwtest-timings.txt" HWTEST_DRIVER_LOG="$RUN/driver.log" HWTEST_LABEL="hwtest, $label" \
        step "hwtest, $label" tools/hwtest.sh "$@"
    local rc=$?
    local counts; counts=$(grep -E '^[0-9]+ passed, [0-9]+ failed, [0-9]+ skipped' "$LAST_OUT" | tail -1)
    [ -n "$counts" ] && RESULTS[$((${#RESULTS[@]} - 1))]="$( [ $rc = 0 ] && echo PASS || { [ $rc = 2 ] && echo SKIP || echo FAIL; } )${US}hwtest, $label$US$counts"
    # Each test's result, before hwtest's own summary, for the summary's "not tested" (tests skipped in every run):
    # `<status>|<test>|<detail>|<run>`. Only the detail can hold a "|" (a command in it), so readers take the run
    # from the last field and the detail from the fields between (hwtest_detail).
    awk -v run="$label" '/^ *== summary/{ exit } /^(PASS|FAIL|SKIP)  /{ s = $1; t = substr($0, 7); d = ""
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

# build_id <binary>: per slice, "<arch> <LC_UUID> <md5 of its __TEXT sections>": what identifies a build. Signing
# rewrites the header's load commands and __LINKEDIT (whose vmsize can grow a page), never __TEXT's sections or
# the UUID the linker gave it, so a build and its signed install give the same lines, and another build doesn't.
build_id() {
    local a sects s
    for a in $(lipo -archs "$1" 2>/dev/null); do
        sects=$(otool -arch "$a" -l "$1" | awk '/^ *sectname / { s = $2; next } /^ *segname / { if (s != "" && $2 == "__TEXT") print s; s = "" }')
        printf '%s %s %s\n' "$a" "$(otool -arch "$a" -l "$1" | awk '/cmd LC_UUID/ { getline; getline; print $2; exit }')" \
            "$(for s in $sects; do otool -arch "$a" -X -s __TEXT "$s" "$1"; done | md5 -q)"
    done
}
# The debug install: the installed binary is this build, by build_id, and the panel says DEBUG.
check_debug_install() {
    local inst="/Library/Audio/Plug-Ins/HAL/$BUNDLE/Contents/MacOS/$DRIVER" want got b
    [ -r "$inst" ] || { echo "could not read $inst"; return 1; }
    want=$(build_id "$DRIVER"); got=$(build_id "$inst")
    [ -n "$want" ] || { echo "could not read the build's slices ($DRIVER)"; return 1; }
    if [ "$want" != "$got" ]; then
        echo "the installed $DRIVER isn't this build: built $(echo "$want" | awk '{ printf "%s%s %s", (NR > 1 ? ", " : ""), $1, $2 }'); installed $(echo "$got" | awk '{ printf "%s%s %s", (NR > 1 ? ", " : ""), $1, $2 }')"
        return 1
    fi
    b=$(panel_field 'Driver Build')
    [ "$b" = DEBUG ] || { echo "the panel says the driver is a $b build, not DEBUG"; return 1; }
    echo "the installed $DRIVER is this build (UUIDs match); the panel says DEBUG"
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
# The driver's log over the whole run: no broken data assumption (LOG_ASSUMPTION); what each stop left behind, by
# tools/stoplog.sh's rule (shared with tools/latency/restartcheck.sh); and the replug routing times (LOG_ROUTED).
# A line the driver doesn't log is "not checked".
check_driver_log() {
    local L="$RUN/driver.log" n a stops r
    [ -s "$L" ] || { echo "the driver's log is empty"; return 1; }
    if [ -n "$LOG_ASSUMPTION" ]; then
        n=$(grep -cE "$LOG_ASSUMPTION" "$L")
        [ "$n" = 0 ] || { echo "$n 'assumption broken' line(s)"; return 1; }
        a="no broken assumption"
    else
        a="broken assumption not checked: the $BOX driver doesn't log it"
    fi
    stops=$("$ROOT/tools/stoplog.sh" "$L") || { echo "$stops"; return 1; }
    if [ -n "$LOG_ROUTED" ]; then
        r=$(grep -oE "$LOG_ROUTED" "$L" | grep -oE '[0-9]+ ms' | paste -sd' ' -)
        r="replug routing: ${r:-none logged}"
    else
        r="replug routing not checked: the $BOX driver doesn't log it"
    fi
    echo "$a; $stops; $r"
}
# Serato DJ Pro's copies on this Mac, found by its bundle ID, not by name: a copy can be renamed, and several
# versions can sit side by side. Spotlight finds what it has indexed, and a scan of SERATO_DIRS (an app there, or
# in a folder there) what it hasn't. serato_copies prints "<version><TAB><path>" for each copy; serato_running the
# same for the copy running, from its process (1: none). serato_pick chooses a version's copy, and serato_from says
# where it is, for a prompt. The same in the kit (sl2kit.sh), its diagnostic (sl2diag.sh) and tools/validate.sh.
SERATO_ID=com.serato.seratodj
SERATO_EXE="Serato DJ Pro"
SERATO_DIRS=("/Applications" "$HOME/Applications")
serato_info() { plutil -extract "$2" raw -o - "$1/Contents/Info.plist" 2>/dev/null; }
serato_copies() {
    local a
    { mdfind "kMDItemCFBundleIdentifier == '$SERATO_ID'" 2>/dev/null
      find "${SERATO_DIRS[@]}" -maxdepth 2 -name '*.app' -type d -prune 2>/dev/null; } | sort -u |
    while IFS= read -r a; do
        [ "$(serato_info "$a" CFBundleIdentifier)" = "$SERATO_ID" ] || continue
        printf '%s\t%s\n' "$(serato_info "$a" CFBundleShortVersionString)" "$a"
    done
    return 0
}
serato_running() {
    local p a
    for p in $(pgrep -x "$SERATO_EXE" 2>/dev/null); do
        a=$(ps -o comm= -p "$p" 2>/dev/null); a=${a%%.app/Contents/MacOS/*}.app
        [ "$(serato_info "$a" CFBundleIdentifier)" = "$SERATO_ID" ] || continue
        printf '%s\t%s\n' "$(serato_info "$a" CFBundleShortVersionString)" "$a"; return 0
    done
    return 1
}
serato_pick() {   # <serato_copies' lines> <version>: that version's copy, one in an Applications folder first
    printf '%s\n' "$1" | awk -F'\t' -v v="$2" -v h="$HOME/Applications/" '$1 == v {
        if (index($2, "/Applications/") == 1 || index($2, h) == 1) { print $2; f = 1; exit } if (o == "") o = $2 }
        END { if (!f && o != "") print o }'
}
serato_from() {   # <path> <en|es>: "from Applications" (/Applications, ~/Applications), else "from <its folder>"
    local d; d=$(dirname "$1")
    case $d in "$HOME"/*) d="~${d#"$HOME"}" ;; esac
    case $d in /Applications | "~/Applications") if [ "$2" = es ]; then echo "desde Aplicaciones"; else echo "from Applications"; fi ;;
        *) if [ "$2" = es ]; then echo "desde $d"; else echo "from $d"; fi ;; esac
}
# Serato DJ Pro 2.5.5: its copy found by bundle ID and named in the prompt, then opened, played and quit by the
# person; then the log over that time must show the decks kept off thru while it streamed (no restore before its
# last stop) and one restore about 1 s after that stop. The result names the copy that ran, from its process,
# with a note if it wasn't 2.5.5.
check_serato() {
    local t0 t1 w=0 lines last_stop restores copies c run v a who
    # The copy of 2.5.5, whatever its name; none: not run, with the versions found.
    copies=$(serato_copies)
    c=$(serato_pick "$copies" 2.5.5)
    [ -n "$c" ] || { echo "not run: no copy of $SERATO 2.5.5 on this Mac$([ -z "$copies" ] ||
        printf ' (found: %s)' "$(printf '%s\n' "$copies" | cut -f1 | paste -sd, - | sed 's/,/, /g')")"; return 2; }
    act client.serato "Open $(basename "$c" .app) $(serato_from "$c" en) with the decks in REL, play timecode, then quit $SERATO." 900
    until pgrep -x "$SERATO" >/dev/null; do sleep 1; w=$((w + 1)); [ $w -ge 900 ] && { echo "not run: $SERATO wasn't opened within 900 s"; return 2; }; done
    # The copy that runs: its version and path; another version than 2.5.5 gets a note.
    run=$(serato_running); v=${run%%$'\t'*}; a=${run#*$'\t'}
    case $a in "$HOME"/*) a="~${a#"$HOME"}" ;; esac
    if [ -z "$run" ]; then who="$SERATO's copy not found from its process"
    else who="$SERATO $v at $a"; [ "$v" = 2.5.5 ] || who="$who; $SERATO $v was opened, not 2.5.5"; fi
    t0=$(now); echo "    $SERATO is running ($who); waiting for it to quit"
    w=0
    while pgrep -x "$SERATO" >/dev/null; do sleep 1; w=$((w + 1)); [ $w -ge 1800 ] && { echo "not run: $SERATO still running after 30 min; $who"; return 2; }; done
    sleep 3; t1=$(now)
    lines=$(log_since "$t0" | grep -E 'Streaming started|Streaming stopped|Analogue thru restored')
    echo "$lines" | grep -q 'Streaming started' || { echo "no stream started while $SERATO ran; $who"; return 1; }
    last_stop=$(echo "$lines" | grep 'Streaming stopped' | tail -1 | cut -c1-23)
    restores=$(echo "$lines" | awk -v s="$last_stop" '/Analogue thru restored/{ t = substr($0, 1, 23); if (t < s) b++; else a++ } END { print b + 0, a + 0 }')
    set -- $restores
    [ "$1" = 0 ] || { echo "$1 thru restore(s) while $SERATO was streaming; $who"; return 1; }
    [ "$2" = 1 ] || { echo "$2 thru restore(s) after its last stop, not 1; $who"; return 1; }
    echo "decks kept off thru while $SERATO ran; thru restored once after it stopped ($(echo "$lines" | tail -2 | cut -c12-23 | paste -sd' ' -)); $who"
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

RUN_T0=$(date +%s)
RUN="$ROOT/build/validate-$(date -r "$RUN_T0" +%Y%m%d-%H%M%S)"
mkdir -p "$RUN"
exec > >(tee "$RUN/validate.txt") 2>&1
tm "# validate's timings (tools/timings.sh reads them): a time as HH:MM:SS, then seconds since run_start"
tm "run_start $(date -r "$RUN_T0" '+%Y-%m-%d %H:%M:%S') 0"
echo "$BOX validation, $(date); this checkout at $(git rev-parse --short HEAD 2>/dev/null)$(git diff --quiet 2>/dev/null || echo ' (with local changes)'), version $VERSION"
echo "Run folder: $RUN"

# The prologue: when the person is needed (times from the measured run in the device block), then the setup,
# confirmed with Return: the run's one wait for a key, since it confirms the setup (the steps at the box wait
# for their changes). The release package's hwtest is phase K (its letter) when every step runs: the tools, the
# pre-checks, the setup, the debug build installed and checked, its hwtest, the extra checks, the package built
# (unless --package), installed and checked, and the round trip.
K=$((1 + ${#PRE_CHECKS[@]} + 1 + 2 + 1 + ${#EXTRA_CHECKS[@]} + (${#PACKAGE} > 0 ? 0 : 1) + 3 + 1))
echo
if [ $PHYSICAL = 1 ] && [ -n "$RUN_MIN" ]; then
    echo "When you're needed (times from a measured run): after Return below, it asks for administrator approval once,"
    echo "checks the setup, and then works by itself. The steps at the box start after $(about_min "$AT_BOX_AFTER_MIN"), in"
    echo "phase $(phase_letter $K) (hwtest on the release package), and take $(about_min "$AT_BOX_FOR_MIN"). The whole run takes $(about_min "$RUN_MIN")."
elif [ $PHYSICAL = 1 ]; then
    echo "When you're needed: after Return below, it asks for administrator approval once, checks the setup, and then"
    echo "works by itself until the steps at the box, in phase $(phase_letter $K) (hwtest on the release package). How long it takes is"
    echo "not yet timed on this model."
elif [ -n "$RUN_MIN" ]; then
    echo "No steps at the box (--no-physical): after Return below, it asks for administrator approval once, checks the"
    echo "setup, and then works by itself for $(about_min "$(awk -v r="$RUN_MIN" -v f="$AT_BOX_FOR_MIN" 'BEGIN { print r - f }')") (times from a measured run)."
else
    echo "No steps at the box (--no-physical): after Return below, it asks for administrator approval once, checks the"
    echo "setup, and then works by itself. How long it takes is not yet timed on this model."
fi
[ $SERATO_STEP = 1 ] && echo "Then, last, the $SERATO step: open $SERATO and quit it when asked."
printf '>>> Connect %s.\n    (press Return when it'\''s set up; validate.setup)\n' "$LOOPBACK"
read -r _ || true      # at the end of input (no terminal), go on: the setup check still measures it
# The one sudo prompt: sudo -k first, so it always comes. sudo is then kept alive for the run, and dropped at
# the end.
sudo -k
sudo -v || { echo "not run: sudo is needed to install the driver"; exit 2; }
( while kill -0 $$ 2>/dev/null; do sudo -n true 2>/dev/null; sleep 30; done ) &
SUDO_PID=$!
cleanup() {
    capture_stop
    kill "$SUDO_PID" 2>/dev/null; wait "$SUDO_PID" 2>/dev/null; sudo -k
}
trap cleanup EXIT
capture_start

# The tools the steps use, the setup checked (the loopback, and what the box reports), then the pre-checks, if
# the device has any: each must pass, or nothing else runs. A setup that can't be measured is said and
# passed over.
build_tools() { make $TOOLS && echo "make $TOOLS: built"; }
step "tools built" build_tools || STOPPED=1
if [ -z "${STOPPED:-}" ]; then
    step "setup checked" tools/hwtest.sh --check-setup
    [ $? = 1 ] && { echo "stopping: the setup isn't right"; STOPPED=1; }
fi
for c in "${PRE_CHECKS[@]+"${PRE_CHECKS[@]}"}"; do
    [ -n "${STOPPED:-}" ] && break
    step "pre-check: $c" bash -c "$c" || { echo "stopping: a pre-check didn't pass"; STOPPED=1; break; }
done

if [ -z "${STOPPED:-}" ]; then
    echo
    echo "== the debug build"
    if step "debug build installed" bash -c "make install DEBUG=1" && wait_box; then
        step "debug install checked" check_debug_install
        hwtest_step "debug build" --loopback --no-physical
        for c in "${EXTRA_CHECKS[@]+"${EXTRA_CHECKS[@]}"}"; do step "$c" bash -c "$c"; done
    else
        result FAIL "debug build installed" "the box didn't come back within 60 s of the install"
    fi

    echo
    echo "== the release package"
    PKG=${PACKAGE:-$ROOT/build/$PKG_FILE}
    [ -n "$PACKAGE" ] || step "package built" make package
    if [ -f "$PKG" ]; then
        since=$(now)
        if step "package installed" sudo installer -pkg "$PKG" -target / && wait_box; then
            step "package install checked" check_package_install "$since"
            step "round trip (${RTLAT_ARGS[*]})" check_rtlat
            if [ $PHYSICAL = 1 ]; then
                hwtest_step "release package" --loopback
                at_box_times
            else
                hwtest_step "release package" --loopback --no-physical
                tm "at_box_none --no-physical"
            fi
            if [ $SERATO_STEP = 1 ]; then
                echo
                echo "== $SERATO"
                tm "serato_start $(clock "$(date +%s)") $(( $(date +%s) - RUN_T0 ))"
                step "$SERATO: thru kept while it runs, back after it quits" check_serato
                tm "serato_end $(clock "$(date +%s)") $(( $(date +%s) - RUN_T0 ))"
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
tm "run_end $(clock "$(date +%s)") $(( $(date +%s) - RUN_T0 ))"

echo
echo "== validate summary"
pass=0; fail=0; skip=0
for r in "${RESULTS[@]}"; do
    IFS=$US read -r s name detail <<< "$r"
    printf '%-4s  %s%s\n' "$s" "$name" "${detail:+: $detail}" | wrap
    case $s in PASS) pass=$((pass + 1)) ;; FAIL) fail=$((fail + 1)) ;; *) skip=$((skip + 1)) ;; esac
done
echo
echo "$pass passed, $fail failed, $skip not run (steps; hwtest's own counts are on its lines)."
H="$RUN/hwtest-results.txt"
# An awk function for hwtest-results.txt's lines: the detail, fields 3 to the one before the last, joined again.
HWTEST_DETAIL='function hwtest_detail(   d, i) { d = $3; for (i = 4; i < NF; i++) d = d "|" $i; return d }'
if [ $fail -gt 0 ] || grep -q '^FAIL|' "$H" 2>/dev/null; then
    echo "Failed:"
    { for r in "${RESULTS[@]}"; do IFS=$US read -r s name detail <<< "$r"; [ "$s" = FAIL ] && echo "  $name: $detail"; done
      [ -f "$H" ] && awk -F'|' "$HWTEST_DETAIL"' $1 == "FAIL" { print "  hwtest (" $NF "), " $2 ": " hwtest_detail() }' "$H"; } | wrap
fi
# Not tested: steps that didn't run, and hwtest's tests that were skipped in every run that had them.
nt=$( { for r in "${RESULTS[@]}"; do IFS=$US read -r s name detail <<< "$r"; [ "$s" = SKIP ] && echo "  $name: $detail"; done
        [ -f "$H" ] && awk -F'|' "$HWTEST_DETAIL"' { seen[$2] = 1; if ($1 != "SKIP") ran[$2] = 1
                else if (!index(why[$2], d = hwtest_detail())) why[$2] = why[$2] (why[$2] == "" ? "" : "; ") d }
            END { for (t in seen) if (!ran[t]) print "  " t ": " why[t] }' "$H" | sort; } )
if [ -z "$SERATO" ]; then nt="$nt
  Serato: no Serato step for this device"
elif [ $SERATO_STEP = 0 ]; then nt="$nt
  $SERATO: no --serato"; fi
[ -n "$nt" ] && { echo "Not tested:"; echo "$nt" | grep -v '^$' | wrap; }
cat "$RUN/configuration.txt" 2>/dev/null || echo "Configuration: $BOX (no hwtest ran)"
# The run's times against the device block's, with the lines to paste where they're not yet timed or off.
"$ROOT/tools/timings.sh" --compare "$AT_BOX_AFTER_MIN" "$AT_BOX_FOR_MIN" "$RUN_MIN" "${RUN#"$ROOT"/}"
echo "Driver log: $RUN/driver.log"
echo "Run folder: $RUN"
if [ $fail = 0 ] && ! grep -q '^FAIL|' "$H" 2>/dev/null; then echo "PASS"; exit 0; fi
[ -n "$RESTORE" ] && echo "To put the released driver back: $RESTORE"
echo "FAIL"; exit 1
