#!/bin/bash
# kittest.sh <slug>: the shared test-kit code and validate's checks, with stand-ins: no box, no app opened, no
# audio, nothing installed. <slug> is the device's file-name prefix (sl2, sl3, sl4: make kittest passes the
# Makefile's SLUG). Prints PASS or FAIL per case and "kittest: PASS" or "kittest: FAIL (<n>)"; exit 0 or 1.
#   1. Serato DJ Pro: the kit's, the diagnostic's and validate's copies of the finder are the same; the finder on
#      fixture app bundles; the kit's Serato step (serato_step) with the box's hook (serato_check, SERATO_FRESH);
#      the diagnostic's list; validate's Serato step.
#   2. validate's check of the driver's log (check_driver_log, with tools/stoplog.sh) on made-up logs.
SLUG=${1:?usage: kittest.sh <slug>, e.g. sl2}
R=$(cd "$(dirname "$0")/../.." && pwd)
KIT=$R/tools/kit/${SLUG}kit.sh; DIAG=$R/tools/kit/${SLUG}diag.sh; V=$R/tools/validate.sh; H=$R/tools/hwtest.sh
for f in "$KIT" "$DIAG" "$V" "$H"; do [ -f "$f" ] || { echo "kittest: no $f"; exit 1; }; done
# The fixtures live in a .noindex folder, so Spotlight never indexes their bundles (a tester's kit on this Mac
# would list them), and go when the test ends.
D=$(mktemp -d "${TMPDIR:-/tmp}/kittest.XXXXXX") || exit 1; trap 'rm -rf "$D"' EXIT; F=$D/fixtures.noindex
mkdir -p "$F/home/Applications" "$F/bin" "$F/Downloads" "$D/logs"
fails=0
ok() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "FAIL  $2"; fails=$((fails + 1)); fi; }
block() { sed -n '/^# =====/,/^# =====/p' "$1"; }

# ---------------------------------------------------------------------------- 1. Serato DJ Pro

app() {   # <path.app> <bundle id> <version>
    mkdir -p "$1/Contents/MacOS"; local p="$1/Contents/Info.plist"
    plutil -create xml1 "$p"; plutil -insert CFBundleIdentifier -string "$2" "$p"; plutil -insert CFBundleShortVersionString -string "$3" "$p"
}
A=$F/home/Applications
app "$A/_Serato DJ Pro 2.5.5.app" com.serato.seratodj 2.5.5
app "$A/Serato DJ Pro.app" com.serato.seratodj 9.9.9
app "$A/Older/Serato DJ Pro 2.app" com.serato.seratodj 2.4.0
app "$A/Another App.app" com.example.other 1.0
app "$F/Downloads/Serato copy.app" com.serato.seratodj 2.5.5
# Stand-ins: Spotlight knows only the copy in Downloads; one Serato process, its executable in OPENED.
printf '%s\n' '#!/bin/bash' "echo \"$F/Downloads/Serato copy.app\"" > "$F/bin/mdfind"
printf '%s\n' '#!/bin/bash' '[ -n "$OPENED" ] && echo 4242' > "$F/bin/pgrep"
printf '%s\n' '#!/bin/bash' 'echo "$OPENED/Contents/MacOS/Serato DJ Pro"' > "$F/bin/ps"
chmod +x "$F/bin/"*
REAL_HOME=$HOME; export PATH="$F/bin:$PATH" HOME=$F/home

# The finder's helpers, from their comment to serato_from's end: the same text in the kit, the diagnostic and
# validate.
helpers() { awk '/^# Serato DJ Pro.s copies on this Mac/ { on = 1 } on { print } on && /^serato_from\(\)/ { f = 1 } f && /^}/ { exit }' "$1"; }
cmp -s <(helpers "$KIT") <(helpers "$DIAG"); ok $? "the kit's and the diagnostic's Serato helpers are the same"
cmp -s <(helpers "$KIT") <(helpers "$V"); ok $? "validate's Serato helpers are the kit's"

# serato_copies: the four Serato copies (one from Spotlight only), not the other app; the version first.
eval "$(helpers "$KIT")"; SERATO_DIRS=("$HOME/Applications")
out=$(serato_copies | sort)
want=$(printf '%s\t%s\n' 2.4.0 "$A/Older/Serato DJ Pro 2.app" 2.5.5 "$A/_Serato DJ Pro 2.5.5.app" 2.5.5 "$F/Downloads/Serato copy.app" 9.9.9 "$A/Serato DJ Pro.app" | sort)
[ "$out" = "$want" ]; ok $? "serato_copies: 4 copies by bundle ID, renamed, in a folder and from Spotlight; not another app's"
[ "$(serato_from "$A/_Serato DJ Pro 2.5.5.app" en)" = "from Applications" ] && [ "$(serato_from "$F/Downloads/x.app" en)" = "from $F/Downloads" ] &&
    [ "$(serato_from "$HOME/Music/x.app" es)" = "desde ~/Music" ]; ok $? "serato_from: Applications, else the folder (~ for the home folder)"
[ "$(serato_pick "$(serato_copies)" 2.5.5)" = "$A/_Serato DJ Pro 2.5.5.app" ] && [ -z "$(serato_pick "$(serato_copies)" 3.0.0)" ]
ok $? "serato_pick: the copy in Applications before Spotlight's in Downloads; none for a version not there"
out=$(OPENED="$A/Serato DJ Pro.app" serato_running); [ "$out" = "$(printf '9.9.9\t%s' "$A/Serato DJ Pro.app")" ]; ok $? "serato_running: the running copy's version and path"
out=$(OPENED= serato_running); [ $? = 1 ] && [ -z "$out" ]; ok $? "serato_running: none running, status 1"

# The kit's Serato step (serato_step, in its body), with the box's SERATO_FRESH; the box's own check
# (serato_check) is a stand-in that records CHECKED, so this tests the shared step on every box.
# kit_step <OPENED> [<fresh> <running>]: the prompts and result; <running> 1: a copy is open before the step
# (the stand-in running() says so until the quit prompt).
kit_step() {
    ( eval "$(helpers "$KIT")"; SERATO_DIRS=("$HOME/Applications")
      eval "$(sed -n '/^serato_step() {/,/^}/p' "$KIT")"
      eval "$(block "$KIT" | grep -E '^SERATO_FRESH=')"
      [ -n "${2:-}" ] && SERATO_FRESH=$2
      RUNNING=${3:-0}
      serato_check() { echo "CHECKED"; }
      act() { echo "ACT $1 | $4 | $5"; [ "$1" = guided.serato.quit ] && RUNNING=0; return 0; }
      record() { echo "RECORD $1 $2 $3 | $4"; }
      wait_until() { return 0; }; running() { [ "$RUNNING" = 1 ]; }; sleep() { :; }
      WAIT_S=3; OPENED=$1; export OPENED; serato_step )
}
block "$KIT" | grep -qE '^SERATO_FRESH=(yes|no)( |$)'; ok $? "kit: the device block sets SERATO_FRESH to yes or no"
block "$KIT" | grep -q '^serato_check() {'; ok $? "kit: the device block has serato_check"
[ "$(grep -c '^serato_step$' "$KIT")" = 1 ]; ok $? "kit: the body runs serato_step once"
out=$(kit_step "$A/_Serato DJ Pro 2.5.5.app" no 0)
echo "$out" | grep -qF 'ACT guided.serato.open | Open _Serato DJ Pro 2.5.5 from Applications. Or type n to skip. | Abre _Serato DJ Pro 2.5.5 desde Aplicaciones. O escribe n para saltar.' &&
    [ "$(echo "$out" | tail -1)" = CHECKED ]; ok $? "kit: names the renamed 2.5.5 copy, then the box's check"
out=$(kit_step "$A/_Serato DJ Pro 2.5.5.app" yes 1)
[ "$(echo "$out" | cut -c1-21 | paste -sd'|' -)" = "ACT guided.serato.qui|ACT guided.serato.ope|CHECKED" ]
ok $? "kit: SERATO_FRESH=yes, a copy open: quit, then open, then the check"
out=$(kit_step "$A/_Serato DJ Pro 2.5.5.app" no 1)
[ "$out" = CHECKED ]; ok $? "kit: SERATO_FRESH=no, a copy open: no prompt to quit or open, straight to the check"
out=$(kit_step "$A/_Serato DJ Pro 2.5.5.app" no 0)
echo "$out" | grep -q '^ACT guided.serato.open' && ! echo "$out" | grep -q '^ACT guided.serato.quit'
ok $? "kit: SERATO_FRESH=no, none open: the open prompt only"
out=$(kit_step "$A/Serato DJ Pro.app" no 0)
echo "$out" | grep -qF 'RECORD SKIP guided.serato SERATO-01 | Serato DJ Pro 9.9.9 was opened, not 2.5.5' && ! echo "$out" | grep -q '^CHECKED'
ok $? "kit: another version opened: SKIP, said plainly, no check"
mv "$A/_Serato DJ Pro 2.5.5.app" "$D/"; mv "$F/Downloads/Serato copy.app" "$D/"
out=$(kit_step "")
echo "$out" | grep -qF 'RECORD SKIP guided.serato SERATO-01 | no copy of Serato DJ Pro 2.5.5 on this Mac (found: ' && echo "$out" | grep -q '9.9.9' &&
    ! echo "$out" | grep -q '^ACT'; ok $? "kit: no 2.5.5: SKIP before any prompt, with the versions found"
mv "$D/_Serato DJ Pro 2.5.5.app" "$A/"

# The diagnostic: every copy, the home folder as ~.
diag() {   # <dir>: the diagnostic's Serato lines, with Spotlight answering nothing
    ( eval "$(helpers "$DIAG")"; SERATO_DIRS=("$1"); mdfind() { :; }
      eval "$(sed -n '/^# Every copy of Serato DJ Pro/,/^}/p' "$DIAG")"; probe_serato )
}
want=$(printf 'serato_dj_pro: %s\n' "2.4.0 at ~/Applications/Older/Serato DJ Pro 2.app" "2.5.5 at ~/Applications/_Serato DJ Pro 2.5.5.app" "9.9.9 at ~/Applications/Serato DJ Pro.app" | sort)
[ "$(diag "$HOME/Applications" | sort)" = "$want" ]; ok $? "diag: every copy, its version, ~ for the home folder"
[ "$(diag "$F/empty")" = "serato_dj_pro: not installed" ]; ok $? "diag: none: not installed"

# validate's Serato step: the 2.5.5 copy named in the prompt; the copy that ran, from its process, in the result.
val_step() {   # <OPENED>: the step's prompt, result and status
    ( eval "$(helpers "$V")"; SERATO_DIRS=("$HOME/Applications"); mdfind() { :; }
      eval "$(sed -n '/^check_serato() {/,/^}/p' "$V")"
      SERATO="Serato DJ Pro"; OPENED=$1; export OPENED; touch "$F/running"
      act() { echo "ACT $1 | $2"; }; pgrep() { [ -n "$OPENED" ] && [ -f "$F/running" ] && echo 4242; }; sleep() { rm -f "$F/running"; }
      now() { echo 0; }; log_since() { printf "%s\n" "2026-12-09 10:00:00.000 Streaming started" "2026-12-09 10:00:05.000 Streaming stopped" \
          "2026-12-09 10:00:06.000 Analogue thru restored"; }
      check_serato; echo "STATUS $?" )
}
out=$(val_step "$A/_Serato DJ Pro 2.5.5.app")
echo "$out" | grep -qF "ACT client.serato | Open _Serato DJ Pro 2.5.5 from Applications with the decks in REL" &&
    echo "$out" | grep -qF "thru restored once after it stopped (10:00:05.000 10:00:06.000); Serato DJ Pro 2.5.5 at ~/Applications/_Serato DJ Pro 2.5.5.app" &&
    echo "$out" | grep -q "^STATUS 0"; ok $? "validate: names the 2.5.5 copy; the result names the copy that ran (~), PASS"
out=$(val_step "$A/Serato DJ Pro.app")
echo "$out" | grep -qF "; Serato DJ Pro 9.9.9 at ~/Applications/Serato DJ Pro.app; Serato DJ Pro 9.9.9 was opened, not 2.5.5" && echo "$out" | grep -q "^STATUS 0"
ok $? "validate: another version opened: the note in the result"
rm -rf "$A/_Serato DJ Pro 2.5.5.app"
out=$(val_step "")
echo "$out" | grep -qF "not run: no copy of Serato DJ Pro 2.5.5 on this Mac (found: " && echo "$out" | grep -q "^STATUS 2" && ! echo "$out" | grep -q "^ACT"
ok $? "validate: no 2.5.5: not run, with the versions found, before any prompt"
export HOME=$REAL_HOME

# ---------------------------------------------------------------------------- 2. the driver's log

# validate's check_driver_log, with the device's names from the two device blocks: the CoreAudio name (BOX),
# and the driver's bundle, log subsystem and log tag for the made-up lines.
eval "$(sed -n '/^check_driver_log() {/,/^}/p' "$V")"
eval "$(block "$V" | grep -E '^BOX=')"
eval "$(block "$H" | grep -E '^(DRIVER_BUNDLE|SUBSYS|LOG_TAG)=')"
ROOT=$R
P="2026-12-09 10:00:00.000000+0000 0x1 x: (${DRIVER_BUNDLE%.driver}) [$SUBSYS:HAL] [$LOG_TAG]"
mk() { mkdir -p "$D/logs/$1"; cat > "$D/logs/$1/driver.log"; }
case_() {   # <name> <expected exit> <case>: the status and line, and the same through stoplog.sh's standard input
    local out rc out2 rc2
    RUN=$D/logs/$3; out=$(check_driver_log); rc=$?
    out2=$("$R/tools/stoplog.sh" < "$RUN/driver.log"); rc2=$?
    case $out in *"$out2"*) [ "$rc2" = "$rc" ] ;; *) false ;; esac && [ "$rc" = "$2" ]
    ok $? "driver log: $1 (exit $rc, standard input exit $rc2): $out"
}
mk slow <<EOF
$P Streaming started on Rane $BOX (48000 Hz)
$P DBG stop: 3 transfer(s) queued and not completed after the second abort
$P Streaming stopped
$P DBG stop: the last queued transfer completed 31.5 ms after the release
$P Streaming started on Rane $BOX (48000 Hz)
EOF
mk still <<EOF
$P Streaming started on Rane $BOX (48000 Hz)
$P DBG stop: 192 transfer(s) queued and not completed after the second abort
$P Streaming stopped
$P DBG stop: still 192 transfer(s) queued 55.0 ms after the last release, at this stream's start
$P Streaming started on Rane $BOX (48000 Hz)
$P DBG stop: 0 transfer(s) queued and not completed after the second abort
$P Streaming stopped
EOF
mk abort-attached <<EOF
$P Streaming started on Rane $BOX (48000 Hz)
$P Stop: the capture pipe's first abort failed: Error Domain=IOUSBHostErrorDomain Code=-536870160 "Unable to abort IO."
$P Streaming stopped
EOF
mk abort-gone <<EOF
$P Streaming started on Rane $BOX (48000 Hz)
$P DBG stop: 2 transfer(s) queued and not completed after the second abort
$P DBG stop: the last queued transfer completed at the release
$P Streaming stopped
$P Streaming started on Rane $BOX (48000 Hz)
$P Rane $BOX USB disconnected
$P Stop: the playback pipe's first abort failed: Error Domain=IOUSBHostErrorDomain Code=-536870160 "Unable to abort IO."
$P Stop: the playback pipe's second abort failed: Error Domain=IOUSBHostErrorDomain Code=-536870160 "Unable to abort IO."
$P DBG stop: 64 transfer(s) queued and not completed after the second abort
$P Streaming stopped (box disconnected)
EOF
mk abort-gone-then-attached < "$D/logs/abort-gone/driver.log"
cat >> "$D/logs/abort-gone-then-attached/driver.log" <<EOF
$P Streaming started on Rane $BOX (48000 Hz)
$P Stop: the capture pipe's first abort failed: Error Domain=IOUSBHostErrorDomain Code=-536870160 "Unable to abort IO."
$P Streaming stopped
EOF
mk undrained-at-end <<EOF
$P Streaming started on Rane $BOX (48000 Hz)
$P DBG stop: 1 transfer(s) queued and not completed after the second abort
$P Streaming stopped
EOF
mk empty < /dev/null
case_ "a completion 31.5 ms after the release" 1 slow
case_ "transfers still queued at the next stream's start" 1 still
case_ "a failed abort with the box attached" 1 abort-attached
case_ "late at the release; failed aborts and 64 left after the box was unplugged" 0 abort-gone
case_ "the same, then a failed abort with the box attached" 1 abort-gone-then-attached
case_ "a count with nothing after it before the log ends" 1 undrained-at-end
RUN=$D/logs/empty; out=$(check_driver_log); rc=$?
[ "$rc" = 1 ] && [ "$out" = "the driver's log is empty" ]; ok $? "driver log: an empty log (exit $rc): $out"
# The LOG_* keys, set here (each block's own are its business): an assumption line fails; with LOG_ASSUMPTION
# empty it is "not checked", never a PASS of the line; the routing times read by LOG_ROUTED, or "not checked"
# without it.
mk keys <<EOF
$P Streaming started on Rane $BOX (48000 Hz)
$P capture: assumption broken: packet 3 has 44 bytes
$P Decks routed as before the unplug; waiting 5 s for the stream to restart (routed 137 ms after the box appeared)
$P Decks routed as before the unplug; waiting 5 s for the stream to restart (routed 90 ms after the box appeared)
$P Streaming stopped
EOF
keys() {   # <LOG_ASSUMPTION> <LOG_ROUTED> <expected exit> <expected text> <name>
    local out rc
    RUN=$D/logs/keys; out=$(LOG_ASSUMPTION=$1 LOG_ROUTED=$2 check_driver_log); rc=$?
    [ "$rc" = "$3" ] && printf '%s\n' "$out" | grep -qF "$4"; ok $? "driver log: $5 (exit $rc): $out"
}
A_RE='capture: assumption broken'; R_RE='routed [0-9]+ ms after the box appeared'
keys "$A_RE" "$R_RE" 1 "1 'assumption broken' line(s)" "LOG_ASSUMPTION set: the line counted"
keys "" "$R_RE" 0 "broken assumption not checked: the $BOX driver doesn't log it" "LOG_ASSUMPTION empty: not checked"
keys "" "$R_RE" 0 "replug routing: 137 ms 90 ms" "LOG_ROUTED: both routing times"
keys "" "" 0 "replug routing not checked: the $BOX driver doesn't log it" "LOG_ROUTED empty: not checked"

[ $fails = 0 ] && echo "kittest: PASS" || { echo "kittest: FAIL ($fails)"; exit 1; }
