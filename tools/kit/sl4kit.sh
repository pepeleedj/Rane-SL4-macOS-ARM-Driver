#!/bin/bash
# The community test kit for a Rane SL box (docs/COMMUNITY-TESTING.md). Run by Test-Kit.command (and its Spanish
# twin, Español/Pruebas.command), from the download, with the driver installed. It answers the auto and guided
# rows of docs/OPEN-QUESTIONS.md, by the design goals of docs/TEST-DESIGN.md:
# - automatic checks first; then short steps, each a ">>>" line that leads with the instruction, with the
#   wait and the step's id on the next line. A step nobody does is SKIPPED, with the reason;
# - each result printed as it is found, and a summary at the end;
# - one zip on the Desktop with the results and the diagnostic (the box's diag script), for a GitHub issue;
# - English, or Spanish when UI_LANG is es (from Español/Pruebas.command).
# It plays only quiet tones (-30 dBFS), never writes the box's firmware, and never starts or quits an app. It
# sends the box only what the driver and the panel's status, stream and watch send.
#
# Everything particular to one box is in the device block below; the rest of this file is the same in every SL
# driver's kit. <BOX>KIT_WAIT_S sets every wait (default 300 s); a test with no tester sets it low.
set -uo pipefail

# >>> ui-lang: the same in every end-user script that speaks Spanish; tools/check-package.sh (check 8) checks the
# copies are identical. UI_LANG comes from the environment: es when one of the download's Español/ commands runs
# this one, en otherwise, whatever the Mac's language (docs/LOCALISATION.md). msg EN ES prints the message in
# that language, with a newline.
[ "${UI_LANG:-}" = es ] || UI_LANG=en
export UI_LANG
msg() {
    if [ "$UI_LANG" = es ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi
}
# <<< ui-lang

# ============================================================================================================
# The device: everything here is particular to the SL 4.
BOX_NAME="SL 4"                              # as printed on the box, and in its issue form's name
BOX_SLUG=sl4                                 # in file names: rane-sl4-results-<date>.zip
REPO=pepeleedj/Rane-SL4-macOS-ARM-Driver
PANEL=/usr/local/bin/sl4panel
DRIVER_PLIST=/Library/Audio/Plug-Ins/HAL/SL4Device.driver/Contents/Info.plist
SUBSYS=com.rane.sl4                          # the driver's log
LOG_TAG=SL4                                  # its lines' "[SL4] "
HOST_BUNDLE='SL4Device\.driver'              # its host process, "Core Audio Driver (SL4Device.driver)"
USB_ID="7365 15 7365 16"                     # USB vendor and product pairs, decimal (1CC5:000F, 1CC5:0010); any one
USB_FIRMWARE=bcdDevice                       # firmware shows as bcdDevice > 0, or "name" (a USB Product Name)
USB_BOOT_BCD="39168"                         # a bcdDevice meaning no firmware (an updater's), if not 0: 0x9900
SERIAL_ALL=RH.01.00                          # the serial every box has; any other is recorded only as "other"
NEEDS=1.4.2                                  # the driver and panel with `stream`, and the log line for BOX-02
WAIT_S=${SL4KIT_WAIT_S:-300}
# The questions the shared steps answer (docs/OPEN-QUESTIONS.md).
Q_MAC=SYS-01; Q_HOST=SYS-04; Q_USB="USB-03 USB-04"; Q_STREAM=FMT-01; Q_TONE="USB-02 SYS-01"; Q_INSTALLER=SYS-05
Q_PAD=FMT-01                                 # the capture pad byte's question; empty if the box's samples have none
NOT_ASKED="PORT-01 to PORT-04 (two computers), FW-02 to FW-06 (firmware updates)"
CONNECT_EN="Connect the SL 4 to this Mac by USB."
CONNECT_ES="Conecta la SL 4 a este Mac por USB."
TONE_PAIR=1                                  # the panel's stream output for the tone
TONE_EN="Bring up the mixer channel for the SL 4's Deck 1 output: a quiet tone is playing there. Type y if you hear it, n if not."
TONE_ES="Sube el canal del mezclador de la salida Deck 1 de la SL 4: ahí suena un tono suave. Escribe s si lo oyes, n si no."
# The steps skipped when no box is connected, with the questions they answer.
NO_BOX_STEPS=("auto.usb USB-03 USB-04" "auto.status FW-01 USB-01 BOX-01" "auto.stream FMT-01" "guided.socket USB-01"
              "guided.power BOX-01" "guided.tone USB-02 SYS-01" "guided.phonocd BOX-02" "guided.serato SERATO-01"
              "special.usb_a USB-01 USB-02")
# The summary's configuration fields for this box.
device_config() { printf 'firmware %s, USB port %s, %s link, USB hubs %s, %s Hz' "${CFG_FW:-?}" "${CFG_PORT:-?}" "${CFG_LINK:-?}" "${CFG_HUBS:-?}" "${CFG_RATE:-?}"; }
box_rate() { field 'Box Rate' | grep -oE '^[0-9]+'; }
rate_is_not() { local r; r=$(box_rate); [ -n "$r" ] && [ "$r" != "$1" ]; }
rate_is() { [ "$(box_rate)" = "$1" ]; }
port_is() { [ "$(field 'USB Port')" = "$1" ]; }
# The box's own automatic checks, after auto.usb: its status, its USB port and the state dump's note 0x60.
device_auto() {
    CFG_FW=$(field 'Firmware Ver'); CFG_PORT=$(field 'USB Port'); CFG_RATE=$(box_rate); CFG_HUBS=$(field 'USB Hubs' | awk '{ print $1 }')
    N60=$(field 'Note 0x60')
    record DONE auto.status "FW-01 USB-01 BOX-01" "firmware ${CFG_FW:-not known}, USB port ${CFG_PORT:-not known}, note 0x60 ${N60:-not known}, rate ${CFG_RATE:-not known} Hz"
}
# The box's own guided steps, after the tone and before the Serato step: a PHONO / CD flip (BOX-02, straight
# after the tone, whose channel it turns down), the USB socket (USB-01) and the power supply (BOX-01).
device_guided() {
    if [ $NEW = 1 ]; then
        t0=$(now)
        ask guided.phonocd "Turn that mixer channel down, then flip Deck 1's PHONO / CD switch and back. Type y when you have, or n to skip." \
            "Baja ese canal del mezclador y mueve el interruptor PHONO / CD del Deck 1 y vuelve a ponerlo. Escribe s cuando lo hayas hecho, o n para saltar."
        if [ "$ANSWER" = yes ]; then
            sleep 1
            new=$(log_since "$t0" "type the driver doesn't know" | tr '\n' ' ')
            record DONE guided.phonocd BOX-02 "flipped; reports of an unknown type: ${new:-none}"
        else
            record SKIP guided.phonocd BOX-02 "not flipped"
        fi
    else
        record SKIP guided.phonocd BOX-02 "the installed driver ($DRV_VER) logs no unknown reports: it needs $NEEDS"
    fi

    ask guided.socket "Which socket is the USB cable in: USB A or USB B? Type A or B." \
        "¿En qué conector está el cable USB: USB A o USB B? Escribe A o B."
    case "$ANSWER" in a | b) SOCKET=$(printf '%s' "$ANSWER" | tr a-z A-Z)
        record DONE guided.socket USB-01 "tester: socket printed USB $SOCKET; the box reports port ${CFG_PORT:-not known}" ;;
        *) SOCKET=; record SKIP guided.socket USB-01 "no answer" ;; esac

    ask guided.power "Is a power supply plugged into the SL 4? Type y or n." \
        "¿Hay una fuente de alimentación enchufada a la SL 4? Escribe s o n."
    case "$ANSWER" in yes | no) record DONE guided.power BOX-01 "power supply: $ANSWER; note 0x60 ${N60:-not known}" ;;
        *) record SKIP guided.power BOX-01 "no answer" ;; esac
}
# The Serato step (SERATO-01): the shared step opens Serato DJ Pro 2.5.5; serato_check then asks what this box
# checks with it open, and records guided.serato. The SL 4's: a track playing through it across the SAMPLE RATE
# switch, which needs no launch, so a copy already open is used (SERATO_FRESH=no).
SERATO_FRESH=no
serato_check() {
    local r0 back held
    ask guided.serato "Play a track in Serato through the SL 4. Is it playing? Type y or n." \
        "Pon una pista en Serato por la SL 4. ¿Está sonando? Escribe s o n."
    if [ "$ANSWER" != yes ]; then record SKIP guided.serato SERATO-01 "Serato not playing through the SL 4"; return; fi
    r0=$(box_rate); t0=$(now)
    act guided.serato.flip "$WAIT_S" change "Move the SAMPLE RATE switch, on the back of the SL 4, to the other side." \
        "Mueve el interruptor SAMPLE RATE, en la parte trasera de la SL 4, al otro lado."
    if ! wait_until "$WAIT_S" rate_is_not "$r0"; then
        record SKIP guided.serato SERATO-01 "the SAMPLE RATE switch didn't move within ${WAIT_S} s"; return
    fi
    act guided.serato.back "$WAIT_S" change "Wait 10 seconds, then move the SAMPLE RATE switch back." \
        "Espera 10 segundos y vuelve a poner el interruptor SAMPLE RATE como estaba."
    back=moved; wait_until "$WAIT_S" rate_is "$r0" || back="not moved back"
    ask guided.serato.seen "Did Serato show its sample-rate message each time, and carry on playing cleanly? Type y or n." \
        "¿Mostró Serato su mensaje de frecuencia de muestreo cada vez, y siguió sonando bien? Escribe s o n."
    held=$(log_since "$t0" 'Stream start held' | wc -l | tr -d ' ')
    case "$ANSWER" in yes | no) record DONE guided.serato SERATO-01 "from $r0 Hz and $back; Serato followed each time: $ANSWER; driver held the restart $held times" ;;
        *) record SKIP guided.serato SERATO-01 "no answer (switch $back; driver held the restart $held times)" ;; esac
}
# The box's optional special steps: the socket printed USB A (USB-01, USB-02), and Rane's own control panel
# on an Intel Mac (SYS-03).
device_special() {
    if [ "${CFG_PORT:-}" = B ] && [ $NEW = 1 ]; then
        act special.usb_a "$WAIT_S" change "Optional: move the USB cable from USB B to USB A. Or type n to skip." \
            "Opcional: pasa el cable USB de USB B a USB A. O escribe n para saltar."
        wait_until "$WAIT_S" port_is A
        case $? in
            0) CFG_PORT=A
               record DONE special.usb_a "USB-01 USB-02" "moved to the socket printed USB A; the box reports port A"
               tone_step guided.tone.usb_a "USB-02" ;;
            2) record SKIP special.usb_a "USB-01 USB-02" "skipped" ;;
            *) record SKIP special.usb_a "USB-01 USB-02" "not moved within ${WAIT_S} s" ;;
        esac
    elif [ "${CFG_PORT:-}" = A ]; then
        record DONE special.usb_a "USB-01 USB-02" "already on port A (see guided.socket and guided.tone)"
    else
        record SKIP special.usb_a "USB-01 USB-02" "the box's port isn't known, or the driver is older than $NEEDS"
    fi
    if [ "$(uname -m)" = x86_64 ] && [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" != 1 ]; then
        ask special.intel_panel "Optional, if you have Rane's own SL 4 control panel: open it. Does it show the SL 4, and do its THRU switches work? Type y or n, or just press Return to skip." \
            "Opcional, si tienes el panel de control de Rane para la SL 4: ábrelo. ¿Muestra la SL 4, y funcionan sus interruptores THRU? Escribe s o n, o pulsa Retorno para saltar."
        case "$ANSWER" in yes | no) record DONE special.intel_panel SYS-03 "tester: $ANSWER" ;; *) record SKIP special.intel_panel SYS-03 "no answer" ;; esac
    else
        record SKIP special.intel_panel SYS-03 "not an Intel Mac"
    fi
}
# ============================================================================================================

KIT_VERSION=@VERSION@
HERE=$(cd "$(dirname "$0")" && pwd)
# The package stamps its version in; run from a checkout, it is VERSION's.
case $KIT_VERSION in @*@) KIT_VERSION=$(tr -d '[:space:]' < "$HERE/../../VERSION" 2>/dev/null || echo unknown) ;; esac
KIT_T0=$(date +%s)
STAMP=$(date -r "$KIT_T0" '+%Y-%m-%d-%H%M%S')
START=$(date -r "$KIT_T0" '+%Y-%m-%d %H:%M:%S')
NAME=rane-$BOX_SLUG-results-$STAMP
WORK=$(mktemp -d "${TMPDIR:-/tmp}/rane-$BOX_SLUG-kit.XXXXXX") || exit 1
OUT=$WORK/$NAME
mkdir -p "$OUT"
RES=$OUT/results.txt
BG=                              # a background stream's pid, stopped on exit

# ---------------------------------------------------------------------------- helpers

# record <DONE|FAIL|SKIP> <step> <question IDs> <detail>: one result, printed and kept, and its time in
# steps.txt: the step's key, its section, its status (done, failed, not-run) and its seconds, as the Sixty-series
# kit's results.json names them, then its start and end. Its section is the kit's heading for its key's prefix
# (auto, phys: the automatic checks; guided: the steps for the tester; special: the special setups), so a step
# skipped early is in its own. A step began at the result before it. The steps that prompt the tester (act) are
# the time at the box: from the first response to a prompt (a change seen, an answer) to the last such step's
# end, so the wait for the tester to start isn't in it; the first prompt's time is kept apart.
T_MARK=$KIT_T0
PROMPTED=0
AT_BOX_P=; AT_BOX_T0=; AT_BOX_T1=
# responded: the tester has responded to a prompt (a change seen, an answer typed); the first one starts the
# time at the box.
responded() { if [ $PROMPTED = 1 ] && [ -z "$AT_BOX_T0" ]; then AT_BOX_T0=$(date +%s); fi; return 0; }
record() {
    printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >> "$RES"
    printf '%-4s  %s (%s): %s\n' "$1" "$2" "$3" "$4"
    local t st sec; t=$(date +%s)
    case $1 in DONE) st=done ;; FAIL) st=failed ;; *) st=not-run ;; esac
    case $2 in guided.*) sec="Steps for the tester" ;; special.*) sec="Special setups" ;; *) sec="Automatic checks" ;; esac
    [ -f "$OUT/steps.txt" ] || printf 'key\tsection\tstatus\tseconds\tstart\tend\n' > "$OUT/steps.txt"
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$2" "$sec" "$st" $((t - T_MARK)) "$(date -r "$T_MARK" +%H:%M:%S)" "$(date -r "$t" +%H:%M:%S)" >> "$OUT/steps.txt"
    if [ $PROMPTED = 1 ]; then
        AT_BOX_T1=$t; PROMPTED=0
    fi
    T_MARK=$t
}
# act <id> <wait s> <change|answer> <EN> <ES>: a step's prompt, the instruction first, then its wait and id.
act() {
    local w
    PROMPTED=1
    [ -n "${AT_BOX_P:-}" ] || AT_BOX_P=$(date +%s)
    if [ "$UI_LANG" = es ]; then
        if [ "$3" = change ]; then w="espera hasta $2 s el cambio"; else w="espera hasta $2 s tu respuesta"; fi
        printf '>>> %s\n    (%s; %s)\n' "$5" "$w" "$1"
    else
        if [ "$3" = change ]; then w="waits up to $2 s for the change"; else w="waits up to $2 s for your answer"; fi
        printf '>>> %s\n    (%s; %s)\n' "$4" "$w" "$1"
    fi
}
# ask <id> <EN> <ES>: ANSWER becomes the tester's first word, in lower case: y or n (s, si, sí and no in
# Spanish), A or B; ANSWER_ALL every word, in lower case. Both empty if they only pressed Return or nothing
# came in time.
ANSWER=
ANSWER_ALL=
ask() {
    act "$1" "$WAIT_S" answer "$2" "$3"
    ANSWER=
    if read -r -t "$WAIT_S" ANSWER; then responded; else ANSWER=; fi
    ANSWER_ALL=$(printf '%s' "$ANSWER" | tr '[:upper:]' '[:lower:]' | tr -s ' ' | sed 's/^ //; s/ $//')
    ANSWER=$(printf '%s' "$ANSWER_ALL" | awk '{ print $1 }')
    case "$ANSWER" in y | yes | s | si | sí | sÍ) ANSWER=yes ;; n | no) ANSWER=no ;; esac
}
# wait_until <seconds> <command...>: until the command succeeds, checked each second. 0 when it did, 1 when
# the time ran out, 2 when the tester typed n to skip.
wait_until() {
    local s=$1 t0=$SECONDS r0 k rc
    shift
    # The wait is in seconds gone, not turns of the loop: bash 3.2's read returns 1 both when its second runs
    # out and at the end of its input, and the check itself can take time.
    while [ $((SECONDS - t0)) -lt "$s" ]; do
        "$@" && { responded; return 0; }
        r0=$SECONDS
        read -r -t 1 k
        rc=$?
        if [ $rc = 0 ]; then case "$k" in n | N | no | NO) responded; return 2 ;; esac
        elif [ $SECONDS = "$r0" ]; then sleep 1; fi   # read returned at once (no terminal to read): wait the second anyway
    done
    return 1
}
ver_ge() {   # <a> <b>: a is b or later (x.y.z)
    awk -v a="$1" -v b="$2" 'BEGIN { split(a, x, "."); split(b, y, ".")
        for (i = 1; i <= 3; i++) { if (x[i] + 0 > y[i] + 0) exit 0; if (x[i] + 0 < y[i] + 0) exit 1 } exit 0 }'
}
running() { pgrep -x "$1" >/dev/null 2>&1; }
not_running() { ! running "$1"; }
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
# The box on USB with its firmware running, from the USB registry: by bcdDevice > 0, or (USB_FIRMWARE=name)
# by a USB Product Name; never with bcdDevice USB_BOOT_BCD. Any of USB_ID's vendor and product pairs.
on_usb() {
    ioreg -p IOUSB -l -w0 2>/dev/null | awk -v ids="$USB_ID" -v fw="$USB_FIRMWARE" -v boot="$USB_BOOT_BCD" '
        BEGIN { k = split(ids, w, /[ \t]+/); for (i = 1; i < k; i += 2) want[w[i] " " w[i + 1]] = 1 }
        /\+-o /{ v = 0; p = 0; b = -1; n = 0 }
        /"idVendor" = /{ v = $NF } /"idProduct" = /{ p = $NF } /"bcdDevice" = /{ b = $NF } /"USB Product Name" = /{ n = 1 }
        ((v " " p) in want) && (fw == "name" ? n : b > 0) && (boot == "" || b != boot + 0) { f = 1 } END { exit !f }'
}
status() { "$PANEL" status 2>/dev/null; }
field() { status | sed -nE "s/^  $1 *: //p" | head -1; }
log_since() {   # <start> <pattern>: the driver's log lines since then that match
    /usr/bin/log show --start "$1" --style compact --predicate "subsystem == \"$SUBSYS\"" 2>/dev/null \
        | grep -E "$2" | sed -E "s/.*\\[$LOG_TAG\\] //"
}
now() { date '+%Y-%m-%d %H:%M:%S'; }
stop_bg() { if [ -n "$BG" ]; then kill -INT "$BG" 2>/dev/null; wait "$BG" 2>/dev/null; BG=; fi; }

# ---------------------------------------------------------------------------- the end: summary and zip

finish() {
    trap - INT TERM
    stop_bg
    local done fail skip t1 at
    # The run's times, for tools/timings.sh and the summary: `key value` lines, a time as HH:MM:SS then
    # seconds since the run's start.
    t1=$(date +%s)
    {
        echo "# the test kit's timings (tools/timings.sh reads them): a time as HH:MM:SS, then seconds since run_start"
        echo "run_start $START 0"
        [ -n "$AT_BOX_P" ] && echo "at_box_prompt_seconds $((AT_BOX_P - KIT_T0))"
        if [ -n "$AT_BOX_T0" ] && [ -n "$AT_BOX_T1" ]; then
            echo "at_box_start $(date -r "$AT_BOX_T0" +%H:%M:%S) $((AT_BOX_T0 - KIT_T0))"
            echo "at_box_end $(date -r "$AT_BOX_T1" +%H:%M:%S) $((AT_BOX_T1 - KIT_T0))"
            echo "at_box_seconds $((AT_BOX_T1 - AT_BOX_T0))"
            echo "at_box_wait_seconds $((AT_BOX_T0 - AT_BOX_P))"
        fi
        echo "run_end $(date -r "$t1" +%H:%M:%S) $((t1 - KIT_T0))"
        echo "run_seconds $((t1 - KIT_T0))"
        echo "config $BOX_NAME, $(device_config); driver ${DRV_VER:-none}, kit $KIT_VERSION; macOS $(sw_vers -productVersion), $(uname -m), $(sysctl -n hw.model 2>/dev/null)"
    } > "$OUT/timings.txt"
    # The whole run, and the time with the box from the tester's first change to the last step, in minutes.
    all=$(awk -v s=$((t1 - KIT_T0)) 'BEGIN { printf "%.1f", s / 60 }')
    at=$([ -n "$AT_BOX_T0" ] && [ -n "$AT_BOX_T1" ] && awk -v s=$((AT_BOX_T1 - AT_BOX_T0)) 'BEGIN { printf "%.1f", s / 60 }')
    done=$(grep -c '^DONE' "$RES" 2>/dev/null); fail=$(grep -c '^FAIL' "$RES" 2>/dev/null); skip=$(grep -c '^SKIP' "$RES" 2>/dev/null)
    {
        printf '\n== Summary\n'
        printf 'Done: %s   Failed: %s   Skipped: %s\n' "${done:-0}" "${fail:-0}" "${skip:-0}"
        if [ "${fail:-0}" != 0 ]; then printf 'Failed:\n'; awk -F'\t' '$1 == "FAIL" { print "  " $2 ": " $4 }' "$RES"; fi
        if [ "${skip:-0}" != 0 ]; then printf 'Skipped:\n'; awk -F'\t' '$1 == "SKIP" { print "  " $2 ": " $4 }' "$RES"; fi
        printf 'Not asked (special setups or unsafe): %s\n' "$NOT_ASKED"
        if [ -n "$at" ]; then
            msg "Time: $all min in all; $at min of it with the $BOX_NAME." "Tiempo: $all min en total; $at min de ellos con la $BOX_NAME."
        else
            msg "Time: $all min in all." "Tiempo: $all min en total."
        fi
        printf 'Configuration: %s, %s; driver %s, kit %s; macOS %s (%s), %s, %s\n' "$BOX_NAME" "$(device_config)" \
            "${DRV_VER:-none}" "$KIT_VERSION" "$(sw_vers -productVersion)" "$(sw_vers -buildVersion)" "$(uname -m)" \
            "$(sysctl -n hw.model 2>/dev/null)"
    } | tee -a "$RES"
    echo ""
    msg "Collecting the diagnostic for the results..." "Recogiendo el diagnóstico para los resultados..."
    /bin/bash "$HERE/${BOX_SLUG}diag.sh" --out "$OUT" --since "$START" > /dev/null
    local zip="$HOME/Desktop/$NAME.zip"
    if (cd "$WORK" && zip -qr "$zip" "$NAME"); then
        msg "Your results: $zip" "Tus resultados: $zip"
        msg "Attach that zip to a new issue (the \"$BOX_NAME test report\" form):" \
            "Adjunta ese zip a un issue nuevo (el formulario \"$BOX_NAME test report\"):"
        msg "  https://github.com/$REPO/issues/new/choose" "  https://github.com/$REPO/issues/new/choose"
        rm -rf "${WORK:?}"
        # A Finder window on the Desktop with the zip selected, said before it opens, so the tester sees which
        # file to attach.
        msg "A Finder window opens with the zip selected." "Se abre una ventana del Finder con el zip seleccionado."
        open -R "$zip" 2>/dev/null || true
    else
        msg "The zip couldn't be written; the results are in $OUT" "No se pudo escribir el zip; los resultados están en $OUT"
    fi
    exit 0
}
trap 'echo ""; msg "Stopped: writing the results so far." "Detenido: escribiendo los resultados hasta ahora."
      record SKIP kit.stopped - "the run was stopped before its end"; finish' INT TERM

# ---------------------------------------------------------------------------- automatic checks

msg "== Automatic checks (nothing to do yet)" "== Comprobaciones automáticas (aún no hay que hacer nada)"
record DONE auto.mac "$Q_MAC" "macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion)), $(uname -m), $(sysctl -n hw.model 2>/dev/null)"

DRV_VER=$(plutil -extract CFBundleVersion raw -o - "$DRIVER_PLIST" 2>/dev/null)
PANEL_VER=$("$PANEL" --version 2>/dev/null | awk '{ print $2 }')
if [ -z "$DRV_VER" ] || [ -z "$PANEL_VER" ]; then
    record SKIP auto.driver - "the driver isn't installed"
    msg "Install the driver first (Install.command), then run this again." \
        "Instala antes el driver (Instalar.command) y vuelve a ejecutar esto."
    finish
fi
record DONE auto.driver - "driver $DRV_VER, panel $PANEL_VER, kit $KIT_VERSION"
NEW=0
ver_ge "$DRV_VER" "$NEEDS" && ver_ge "$PANEL_VER" "$NEEDS" && NEW=1

if pgrep -f "^Core Audio Driver \\($HOST_BUNDLE\\)\$" >/dev/null 2>&1; then h="its own host process"
elif pgrep -f '^Core Audio Driver \(' >/dev/null 2>&1; then h="no host process of its own (other drivers have one)"
else h="no driver host processes at all"; fi
record DONE auto.host "$Q_HOST" "coreaudiod runs the driver in $h"

if ! on_usb; then
    echo ""
    act phys.connect "$WAIT_S" change "$CONNECT_EN" "$CONNECT_ES"
    if ! wait_until "$WAIT_S" on_usb; then
        record SKIP phys.connect - "no $BOX_NAME seen on USB within ${WAIT_S} s"
        for s in "${NO_BOX_STEPS[@]}"; do record SKIP "${s%% *}" "${s#* }" "no $BOX_NAME connected"; done
        ask guided.installer "When you installed the driver, was the installer's window in your Mac's language? Type y or n, or just press Return if you don't remember." \
            "Cuando instalaste el driver, ¿la ventana del instalador estaba en el idioma de tu Mac? Escribe s o n, o pulsa Retorno si no te acuerdas."
        case "$ANSWER" in yes | no) record DONE guided.installer "$Q_INSTALLER" "tester: $ANSWER" ;; *) record SKIP guided.installer "$Q_INSTALLER" "no answer" ;; esac
        finish
    fi
    sleep 3   # the driver opens the box
fi

# The box's USB identity and link, from the registry; the serial only as SERIAL_ALL or other.
ID=$(ioreg -p IOUSB -l -w0 2>/dev/null | awk -v ids="$USB_ID" -v all="$SERIAL_ALL" '
    BEGIN { k = split(ids, w, /[ \t]+/); for (i = 1; i < k; i += 2) want[w[i] " " w[i + 1]] = 1 }
    /\+-o / { if ((v " " p) in want) { found = 1; exit } v = 0; p = 0; b = ""; prod = ""; ser = ""; sp = "" }
    /"idVendor" = / { v = $NF } /"idProduct" = / { p = $NF } /"bcdDevice" = / { b = $NF }
    /"(USB Product Name|kUSBProductString)" = / { prod = $0; sub(/.*= /, "", prod) }
    /"(USB Serial Number|kUSBSerialNumberString)" = / { ser = $0; sub(/.*= /, "", ser); ser = (ser == "\"" all "\"") ? all : "other" }
    /"Device Speed" = / { sp = $NF }
    END { if (found || ((v " " p) in want)) printf "product ID %d, bcdDevice 0x%04x, product %s, serial %s, registry speed %s", p, b, prod, ser, sp }')
CFG_LINK=$(field 'USB Link')
record DONE auto.usb "$Q_USB" "${ID:-not found in the registry}; the box's link (0x0a): ${CFG_LINK:-not known}"

device_auto

if [ $NEW = 1 ]; then
    t0=$(now)
    if "$PANEL" stream 10 > "$OUT/stream-silence.txt" 2>&1; then
        record DONE auto.stream "$Q_STREAM" "10 s of silence through the driver; $(tail -1 "$OUT/stream-silence.txt")"
    else
        record FAIL auto.stream "$Q_STREAM" "the stream didn't run: $(tail -1 "$OUT/stream-silence.txt")"
    fi
    # The capture pad byte, if the box's samples have one: the driver logs one line at the stream's stop if
    # any sample's pad byte wasn't 0.
    if [ -n "$Q_PAD" ]; then
        sleep 2
        pad=$(log_since "$t0" 'non-zero pad byte' | tail -1)
        record DONE auto.padbyte "$Q_PAD" "${pad:-no capture sample had a non-zero pad byte}"
    fi
else
    record SKIP auto.stream "$Q_STREAM" "the installed driver ($DRV_VER) is older than $NEEDS: install this download's driver"
fi

# ---------------------------------------------------------------------------- steps for the tester

echo ""
msg "== A few steps for you. Each one waits. Press Return without typing anything to skip a question." \
    "== Unos pasos para ti. Cada uno espera. Pulsa Retorno sin escribir nada para saltar una pregunta."

tone_step() {   # <step id> <question IDs>
    "$PANEL" stream "$WAIT_S" "$TONE_PAIR" > "$OUT/$1.txt" 2>&1 &
    BG=$!
    ask "$1" "$TONE_EN" "$TONE_ES"
    local a=$ANSWER rc
    kill -INT "$BG" 2>/dev/null; wait "$BG"; rc=$?; BG=
    if [ "$rc" != 0 ] && [ "$rc" != 130 ]; then
        record FAIL "$1" "$2" "the tone's stream stopped: $(tail -1 "$OUT/$1.txt")"
    elif [ "$a" = yes ] || [ "$a" = no ]; then
        record DONE "$1" "$2" "heard the tone: $a"
    else
        record SKIP "$1" "$2" "no answer"
    fi
}
if [ $NEW = 1 ]; then tone_step guided.tone "$Q_TONE"; else record SKIP guided.tone "$Q_TONE" "the installed driver is older than $NEEDS"; fi

device_guided

# Serato DJ Pro 2.5.5 (SERATO-01): its copy, found by bundle ID whatever its name (serato_copies), opened and its
# version checked; the box's serato_check then asks what the box checks with it open, and records the step.
serato_step() {
    local copies c name ver
    # The copy of 2.5.5; none: say so, with the versions found.
    copies=$(serato_copies)
    c=$(serato_pick "$copies" 2.5.5)
    if [ -z "$c" ]; then
        record SKIP guided.serato SERATO-01 "no copy of Serato DJ Pro 2.5.5 on this Mac$([ -z "$copies" ] ||
            printf ' (found: %s)' "$(printf '%s\n' "$copies" | cut -f1 | paste -sd, - | sed 's/,/, /g')")"
        return
    fi
    name=$(basename "$c" .app)
    # Where the box's check needs the launch (SERATO_FRESH=yes), a copy already running quits first.
    if [ "$SERATO_FRESH" = yes ] && running "$SERATO_EXE"; then
        act guided.serato.quit "$WAIT_S" change "Quit Serato DJ Pro. Or type n to skip the Serato step." \
            "Cierra Serato DJ Pro. O escribe n para saltar el paso de Serato."
        if ! wait_until "$WAIT_S" not_running "$SERATO_EXE"; then record SKIP guided.serato SERATO-01 "Serato not quit"; return; fi
    fi
    # Open the 2.5.5 copy, by its name, unless a copy is open; another version answers nothing for SERATO-01.
    if ! running "$SERATO_EXE"; then
        act guided.serato.open "$WAIT_S" change "Open $name $(serato_from "$c" en). Or type n to skip." \
            "Abre $name $(serato_from "$c" es). O escribe n para saltar."
        if ! wait_until "$WAIT_S" running "$SERATO_EXE"; then record SKIP guided.serato SERATO-01 "Serato not opened"; return; fi
    fi
    ver=$(serato_running | cut -f1)
    if [ "$ver" != 2.5.5 ]; then record SKIP guided.serato SERATO-01 "Serato DJ Pro ${ver:-(version not known)} was opened, not 2.5.5"; return; fi
    serato_check
}
serato_step

ask guided.installer "When you installed the driver, was the installer's window in your Mac's language? Type y or n, or just press Return if you don't remember." \
    "Cuando instalaste el driver, ¿la ventana del instalador estaba en el idioma de tu Mac? Escribe s o n, o pulsa Retorno si no te acuerdas."
case "$ANSWER" in yes | no) record DONE guided.installer "$Q_INSTALLER" "tester: $ANSWER" ;; *) record SKIP guided.installer "$Q_INSTALLER" "no answer" ;; esac

# ---------------------------------------------------------------------------- optional: special setups

device_special

finish
