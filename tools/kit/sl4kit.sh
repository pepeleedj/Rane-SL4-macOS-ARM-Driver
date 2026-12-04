#!/bin/bash
# sl4kit.sh — the Rane SL 4 community test kit (docs/COMMUNITY-TESTING.md). Run by Pruebas-Rane-SL4.command,
# from the download, with the driver installed. It answers the auto and guided rows of
# docs/OPEN-QUESTIONS.md, by the design goals of docs/TEST-DESIGN.md:
# - automatic checks first; then short steps, each a ">>>" line that leads with the instruction, with the
#   wait and the step's id on the next line. A step nobody does is SKIPPED, with the reason;
# - each result printed as it is found, and a summary at the end;
# - one zip on the Desktop with the results and the diagnostic (sl4diag.sh), for a GitHub issue;
# - English or Spanish, by the Mac's language.
# It plays only quiet tones (-30 dBFS), never writes the box's firmware, and never starts or quits an app. It
# sends the box only what the driver and `sl4panel status` send.
#
# SL4KIT_WAIT_S sets every wait (default 300 s); a test with no tester sets it low.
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

KIT_VERSION=@VERSION@
HERE=$(cd "$(dirname "$0")" && pwd)
# The package stamps its version in; run from a checkout, it is VERSION's.
case $KIT_VERSION in @*@) KIT_VERSION=$(tr -d '[:space:]' < "$HERE/../../VERSION" 2>/dev/null || echo unknown) ;; esac
NEEDS=1.4.2                     # the driver and sl4panel this kit needs for `sl4panel stream` and BOX-02
WAIT_S=${SL4KIT_WAIT_S:-300}
PANEL=/usr/local/bin/sl4panel
DRIVER_PLIST=/Library/Audio/Plug-Ins/HAL/SL4Device.driver/Contents/Info.plist
STAMP=$(date '+%Y-%m-%d-%H%M%S')
START=$(date '+%Y-%m-%d %H:%M:%S')
NAME=rane-sl4-results-$STAMP
WORK=$(mktemp -d "${TMPDIR:-/tmp}/rane-sl4-kit.XXXXXX") || exit 1
OUT=$WORK/$NAME
mkdir -p "$OUT"
RES=$OUT/results.txt
BG=                              # a background stream's pid, stopped on exit

# ---------------------------------------------------------------------------- helpers

# record <DONE|FAIL|SKIP> <step> <question IDs> <detail>: one result, printed and kept.
record() {
    printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >> "$RES"
    printf '%-4s  %s (%s): %s\n' "$1" "$2" "$3" "$4"
}
# act <id> <wait s> <change|answer> <EN> <ES>: a step's prompt, the instruction first, then its wait and id.
act() {
    local w
    if [ "$UI_LANG" = es ]; then
        if [ "$3" = change ]; then w="espera hasta $2 s el cambio"; else w="espera hasta $2 s tu respuesta"; fi
        printf '>>> %s\n    (%s; %s)\n' "$5" "$w" "$1"
    else
        if [ "$3" = change ]; then w="waits up to $2 s for the change"; else w="waits up to $2 s for your answer"; fi
        printf '>>> %s\n    (%s; %s)\n' "$4" "$w" "$1"
    fi
}
# ask <id> <EN> <ES>: ANSWER becomes the tester's first word, in lower case: y or n (s, si, sí and no in
# Spanish), A or B; empty if they only pressed Enter or nothing came in time.
ANSWER=
ask() {
    act "$1" "$WAIT_S" answer "$2" "$3"
    ANSWER=
    read -r -t "$WAIT_S" ANSWER || ANSWER=
    ANSWER=$(printf '%s' "$ANSWER" | tr '[:upper:]' '[:lower:]' | awk '{ print $1 }')
    case "$ANSWER" in y | yes | s | si | sí | sÍ) ANSWER=yes ;; n | no) ANSWER=no ;; esac
}
# wait_until <seconds> <command...>: until the command succeeds, checked each second. 0 when it did, 1 when
# the time ran out, 2 when the tester typed n to skip.
wait_until() {
    local s=$1 t=0 k rc
    shift
    while [ "$t" -lt "$s" ]; do
        "$@" && return 0
        read -r -t 1 k
        rc=$?
        if [ $rc = 0 ]; then case "$k" in n | N | no | NO) return 2 ;; esac
        elif [ $rc -le 128 ]; then sleep 1; fi   # no terminal to read: wait the second anyway
        t=$((t + 1))
    done
    return 1
}
ver_ge() {   # <a> <b>: a is b or later (x.y.z)
    awk -v a="$1" -v b="$2" 'BEGIN { split(a, x, "."); split(b, y, ".")
        for (i = 1; i <= 3; i++) { if (x[i] + 0 > y[i] + 0) exit 0; if (x[i] + 0 < y[i] + 0) exit 1 } exit 0 }'
}
# The box on USB with its firmware running (1CC5:000F = 7365:15, or 0010 = 16; bcdDevice not 0x9900).
on_usb() {
    ioreg -p IOUSB -l -w0 2>/dev/null | awk '/\+-o /{ v = 0; p = 0; b = -1 } /"idVendor" = /{ v = $NF }
        /"idProduct" = /{ p = $NF } /"bcdDevice" = /{ b = $NF } v == 7365 && (p == 15 || p == 16) && b > 0 && b != 39168 { f = 1 } END { exit !f }'
}
status() { "$PANEL" status 2>/dev/null; }
field() { status | sed -nE "s/^  $1 *: //p" | head -1; }
box_rate() { field 'Box Rate' | grep -oE '^[0-9]+'; }
rate_is_not() { local r; r=$(box_rate); [ -n "$r" ] && [ "$r" != "$1" ]; }
rate_is() { [ "$(box_rate)" = "$1" ]; }
port_is() { [ "$(field 'USB Port')" = "$1" ]; }
log_since() {   # <start> <pattern>: the driver's log lines since then that match
    /usr/bin/log show --start "$1" --style compact --predicate 'subsystem == "com.rane.sl4"' 2>/dev/null \
        | grep -E "$2" | sed -E 's/.*\[SL4\] //'
}
now() { date '+%Y-%m-%d %H:%M:%S'; }
stop_bg() { if [ -n "$BG" ]; then kill -INT "$BG" 2>/dev/null; wait "$BG" 2>/dev/null; BG=; fi; }

# ---------------------------------------------------------------------------- the end: summary and zip

finish() {
    trap - INT TERM
    stop_bg
    local done fail skip
    done=$(grep -c '^DONE' "$RES" 2>/dev/null); fail=$(grep -c '^FAIL' "$RES" 2>/dev/null); skip=$(grep -c '^SKIP' "$RES" 2>/dev/null)
    {
        printf '\n== Summary\n'
        printf 'Done: %s   Failed: %s   Skipped: %s\n' "${done:-0}" "${fail:-0}" "${skip:-0}"
        if [ "${fail:-0}" != 0 ]; then printf 'Failed:\n'; awk -F'\t' '$1 == "FAIL" { print "  " $2 ": " $4 }' "$RES"; fi
        if [ "${skip:-0}" != 0 ]; then printf 'Skipped:\n'; awk -F'\t' '$1 == "SKIP" { print "  " $2 ": " $4 }' "$RES"; fi
        printf 'Not asked (special setups or unsafe): PORT-01 to PORT-04 (two computers), FW-02 to FW-06 (firmware updates)\n'
        printf 'Configuration: SL 4, firmware %s, USB port %s, %s link, USB hubs %s, %s Hz; driver %s, kit %s; macOS %s (%s), %s, %s\n' \
            "${CFG_FW:-?}" "${CFG_PORT:-?}" "${CFG_LINK:-?}" "${CFG_HUBS:-?}" "${CFG_RATE:-?}" "${DRV_VER:-none}" "$KIT_VERSION" \
            "$(sw_vers -productVersion)" "$(sw_vers -buildVersion)" "$(uname -m)" "$(sysctl -n hw.model 2>/dev/null)"
    } | tee -a "$RES"
    echo ""
    msg "Collecting the diagnostic for the results..." "Recogiendo el diagnóstico para los resultados..."
    bash "$HERE/sl4diag.sh" --out "$OUT" --since "$START" > /dev/null
    local zip="$HOME/Desktop/$NAME.zip"
    if (cd "$WORK" && zip -qr "$zip" "$NAME"); then
        msg "Your results: $zip" "Tus resultados: $zip"
        msg "Attach that zip to a new issue (the \"SL 4 test results\" form):" "Adjunta ese zip a un issue nuevo (el formulario \"SL 4 test results\"):"
        msg "  https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/issues/new/choose" \
            "  https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/issues/new/choose"
        rm -rf "${WORK:?}"
    else
        msg "The zip couldn't be written; the results are in $OUT" "No se pudo escribir el zip; los resultados están en $OUT"
    fi
    exit 0
}
trap 'echo ""; msg "Stopped: writing the results so far." "Detenido: escribiendo los resultados hasta ahora."
      record SKIP kit.stopped - "the run was stopped before its end"; finish' INT TERM

# ---------------------------------------------------------------------------- automatic checks

msg "== Automatic checks (nothing to do yet)" "== Comprobaciones automáticas (aún no hay que hacer nada)"
record DONE auto.mac SYS-01 "macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion)), $(uname -m), $(sysctl -n hw.model 2>/dev/null)"

DRV_VER=$(plutil -extract CFBundleVersion raw -o - "$DRIVER_PLIST" 2>/dev/null)
PANEL_VER=$("$PANEL" --version 2>/dev/null | awk '{ print $2 }')
if [ -z "$DRV_VER" ] || [ -z "$PANEL_VER" ]; then
    record SKIP auto.driver - "the driver isn't installed"
    msg "Install the driver first (Instalar-Rane-SL4.command), then run this again." \
        "Instala antes el driver (Instalar-Rane-SL4.command) y vuelve a ejecutar esto."
    finish
fi
record DONE auto.driver - "driver $DRV_VER, sl4panel $PANEL_VER, kit $KIT_VERSION"
NEW=0
ver_ge "$DRV_VER" "$NEEDS" && ver_ge "$PANEL_VER" "$NEEDS" && NEW=1

if pgrep -f '^Core Audio Driver \(SL4Device\.driver\)$' >/dev/null 2>&1; then h="its own host process"
elif pgrep -f '^Core Audio Driver \(' >/dev/null 2>&1; then h="no host process of its own (other drivers have one)"
else h="no driver host processes at all"; fi
record DONE auto.host SYS-04 "coreaudiod runs the driver in $h"

if ! on_usb; then
    echo ""
    act phys.connect "$WAIT_S" change "Connect the SL 4 to this Mac by USB and switch it on." \
        "Conecta la SL 4 a este Mac por USB y enciéndela."
    if ! wait_until "$WAIT_S" on_usb; then
        record SKIP phys.connect - "no SL 4 seen on USB within ${WAIT_S} s"
        for s in "auto.usb USB-03 USB-04" "auto.status FW-01 USB-01 BOX-01" "auto.stream FMT-01" "guided.socket USB-01" \
                 "guided.power BOX-01" "guided.tone USB-02 SYS-01" "guided.phonocd BOX-02" "guided.serato SERATO-01" \
                 "special.usb_a USB-01 USB-02"; do
            record SKIP "${s%% *}" "${s#* }" "no SL 4 connected"
        done
        ask guided.installer "When you installed the driver, was the installer's window in your Mac's language? Type y or n, or just press Enter if you don't remember." \
            "Cuando instalaste el driver, ¿la ventana del instalador estaba en el idioma de tu Mac? Escribe s o n, o pulsa Enter si no te acuerdas."
        case "$ANSWER" in yes | no) record DONE guided.installer SYS-05 "tester: $ANSWER" ;; *) record SKIP guided.installer SYS-05 "no answer" ;; esac
        finish
    fi
    sleep 3   # the driver opens the box
fi

# The box's USB identity and link, from the registry; the serial only as RH.01.00 or other.
ID=$(ioreg -p IOUSB -l -w0 2>/dev/null | awk '
    /\+-o / { if (v == 7365 && (p == 15 || p == 16)) { found = 1; exit } v = 0; p = 0; b = ""; prod = ""; ser = ""; sp = "" }
    /"idVendor" = / { v = $NF } /"idProduct" = / { p = $NF } /"bcdDevice" = / { b = $NF }
    /"(USB Product Name|kUSBProductString)" = / { prod = $0; sub(/.*= /, "", prod) }
    /"(USB Serial Number|kUSBSerialNumberString)" = / { ser = $0; sub(/.*= /, "", ser); ser = (ser == "\"RH.01.00\"") ? "RH.01.00" : "other" }
    /"Device Speed" = / { sp = $NF }
    END { if (found || (v == 7365 && (p == 15 || p == 16))) printf "product ID %d, bcdDevice 0x%04x, product %s, serial %s, registry speed %s", p, b, prod, ser, sp }')
CFG_LINK=$(field 'USB Link')
record DONE auto.usb "USB-03 USB-04" "${ID:-not found in the registry}; the box's link (0x0a): ${CFG_LINK:-not known}"

CFG_FW=$(field 'Firmware Ver'); CFG_PORT=$(field 'USB Port'); CFG_RATE=$(box_rate); CFG_HUBS=$(field 'USB Hubs' | awk '{ print $1 }')
N60=$(field 'Note 0x60')
record DONE auto.status "FW-01 USB-01 BOX-01" "firmware ${CFG_FW:-not known}, USB port ${CFG_PORT:-not known}, note 0x60 ${N60:-not known}, rate ${CFG_RATE:-not known} Hz"

if [ $NEW = 1 ]; then
    t0=$(now)
    if "$PANEL" stream 10 > "$OUT/stream-silence.txt" 2>&1; then
        record DONE auto.stream FMT-01 "10 s of silence through the driver; $(tail -1 "$OUT/stream-silence.txt")"
    else
        record FAIL auto.stream FMT-01 "the stream didn't run: $(tail -1 "$OUT/stream-silence.txt")"
    fi
    sleep 2
    pad=$(log_since "$t0" 'non-zero pad byte' | tail -1)
    record DONE auto.padbyte FMT-01 "${pad:-no capture sample had a non-zero pad byte}"
else
    record SKIP auto.stream FMT-01 "the installed driver ($DRV_VER) is older than $NEEDS: install this download's driver"
fi

# ---------------------------------------------------------------------------- steps for the tester

echo ""
msg "== A few steps for you. Each one waits; press Enter without typing anything to skip a question." \
    "== Unos pasos para ti. Cada uno espera; pulsa Enter sin escribir nada para saltar una pregunta."

ask guided.socket "Which socket is the USB cable in: USB A or USB B? Type A or B." \
    "¿En qué conector está el cable USB: USB A o USB B? Escribe A o B."
case "$ANSWER" in a | b) SOCKET=$(printf '%s' "$ANSWER" | tr a-z A-Z)
    record DONE guided.socket USB-01 "tester: socket printed USB $SOCKET; the box reports port ${CFG_PORT:-not known}" ;;
    *) SOCKET=; record SKIP guided.socket USB-01 "no answer" ;; esac

ask guided.power "Is a power supply plugged into the SL 4? Type y or n." \
    "¿Hay una fuente de alimentación enchufada a la SL 4? Escribe s o n."
case "$ANSWER" in yes | no) record DONE guided.power BOX-01 "power supply: $ANSWER; note 0x60 ${N60:-not known}" ;;
    *) record SKIP guided.power BOX-01 "no answer" ;; esac

tone_step() {   # <step id> <question IDs>
    "$PANEL" stream "$WAIT_S" 1 > "$OUT/$1.txt" 2>&1 &
    BG=$!
    ask "$1" "Bring up the mixer channel for the SL 4's Deck 1 output: a quiet tone is playing there. Type y if you hear it, n if not." \
        "Sube el canal del mezclador de la salida Deck 1 de la SL 4: ahí suena un tono suave. Escribe s si lo oyes, n si no."
    local a=$ANSWER rc
    kill -INT "$BG" 2>/dev/null; wait "$BG"; rc=$?; BG=
    if [ "$rc" != 0 ] && [ "$rc" != 130 ]; then
        record FAIL "$1" "$2" "the tone's stream stopped: $(tail -1 "$OUT/$1.txt")"
    elif [ "$a" = yes ] || [ "$a" = no ]; then
        record DONE "$1" "$2" "heard the tone on Deck 1's output: $a; port ${CFG_PORT:-not known}"
    else
        record SKIP "$1" "$2" "no answer"
    fi
}
if [ $NEW = 1 ]; then tone_step guided.tone "USB-02 SYS-01"; else record SKIP guided.tone "USB-02 SYS-01" "the installed driver is older than $NEEDS"; fi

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

SERATO_VER=$(plutil -extract CFBundleShortVersionString raw -o - "/Applications/Serato DJ Pro.app/Contents/Info.plist" 2>/dev/null)
if [ "$SERATO_VER" != 2.5.5 ]; then
    record SKIP guided.serato SERATO-01 "Serato DJ Pro 2.5.5 isn't installed"
else
    ask guided.serato "Is Serato DJ Pro 2.5.5 open and playing through the SL 4 right now? Type y or n." \
        "¿Está Serato DJ Pro 2.5.5 abierto y sonando por la SL 4 ahora mismo? Escribe s o n."
    if [ "$ANSWER" != yes ]; then
        record SKIP guided.serato SERATO-01 "Serato not playing through the SL 4"
    else
        r0=$(box_rate); t0=$(now)
        act guided.serato.flip "$WAIT_S" change "Move the SAMPLE RATE switch, on the back of the SL 4, to the other side." \
            "Mueve el interruptor SAMPLE RATE, en la parte trasera de la SL 4, al otro lado."
        if ! wait_until "$WAIT_S" rate_is_not "$r0"; then
            record SKIP guided.serato SERATO-01 "the SAMPLE RATE switch didn't move within ${WAIT_S} s"
        else
            act guided.serato.back "$WAIT_S" change "Wait 10 seconds, then move the SAMPLE RATE switch back." \
                "Espera 10 segundos y vuelve a poner el interruptor SAMPLE RATE como estaba."
            back=moved; wait_until "$WAIT_S" rate_is "$r0" || back="not moved back"
            ask guided.serato.seen "Did Serato show its sample-rate message each time, and carry on playing cleanly? Type y or n." \
                "¿Mostró Serato su mensaje de frecuencia de muestreo cada vez, y siguió sonando bien? Escribe s o n."
            held=$(log_since "$t0" 'Stream start held' | wc -l | tr -d ' ')
            case "$ANSWER" in yes | no) record DONE guided.serato SERATO-01 "from $r0 Hz and $back; Serato followed each time: $ANSWER; driver held the restart $held times" ;;
                *) record SKIP guided.serato SERATO-01 "no answer (switch $back; driver held the restart $held times)" ;; esac
        fi
    fi
fi

ask guided.installer "When you installed the driver, was the installer's window in your Mac's language? Type y or n, or just press Enter if you don't remember." \
    "Cuando instalaste el driver, ¿la ventana del instalador estaba en el idioma de tu Mac? Escribe s o n, o pulsa Enter si no te acuerdas."
case "$ANSWER" in yes | no) record DONE guided.installer SYS-05 "tester: $ANSWER" ;; *) record SKIP guided.installer SYS-05 "no answer" ;; esac

# ---------------------------------------------------------------------------- optional: special setups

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
    ask special.intel_panel "Optional, if you have Rane's own SL 4 control panel: open it. Does it show the SL 4, and do its THRU switches work? Type y or n, or just press Enter to skip." \
        "Opcional, si tienes el panel de control de Rane para la SL 4: ábrelo. ¿Muestra la SL 4, y funcionan sus interruptores THRU? Escribe s o n, o pulsa Enter para saltar."
    case "$ANSWER" in yes | no) record DONE special.intel_panel SYS-03 "tester: $ANSWER" ;; *) record SKIP special.intel_panel SYS-03 "no answer" ;; esac
else
    record SKIP special.intel_panel SYS-03 "not an Intel Mac"
fi

finish
