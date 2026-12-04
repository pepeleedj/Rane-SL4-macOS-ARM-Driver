#!/bin/bash
# check-package.sh <package> [version] [zip] — static checks of a built installer package and its download
# zip (default: Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip beside the package), run by `make package`.
# Nothing is installed or run: the package is only listed and expanded, and the zip listed and unpacked,
# into a temporary folder. The checks are numbered as in the list the SL 2, SL 3, SL 4 and Sixty-series
# drivers share (docs/LOCALISATION.md, section 6, for 7-9); 10, the Sixty-series driver's simulated mixer,
# has no SL 4 counterpart.
#   1. Its payload, as pkgutil --payload-files lists it, is exactly Installer/package/payload.txt.
#   2. Its receipt ID is com.pepelee.ranesl4.driver, and the package, the driver and the control panel app
#      carry the version (default: VERSION); no page is left with @VERSION@; the installer's background
#      (drawn from the app's icon) is a PNG in its resources.
#   3. Every Mach-O file has an arm64 and an x86_64 slice, each built for macOS 12.0 (the control panel app
#      13.0, build-app.sh's -target), and a valid signature; the driver is a release build (no debug log
#      lines).
#   4. The stub kext's CFBundleVersion (SL4.10.9.kext, Info.plist only, where Serato DJ Pro 2.5.5 looks for
#      Rane's kext) passes Serato's version check: at least 2.0.0b3, with each dotted part read as hex.
#   5. bash -n passes on every script in Installer/, tools/ and the package (and sh -n on /bin/sh ones).
#   6. The tools: sl4panel, sl4dump and sl4flash are in /usr/local/bin; the zip holds the Installer folder's
#      commands, both instruction files and the package, tools/firmware's extractor, README and install
#      script, and the test kit (tools/kit), with its version stamped in and no firmware tool or command in
#      it; and neither the package nor the zip holds a firmware image (a .bin file, or any file starting
#      with Rane's image header, "Copyright 20").
#   7. The installer's languages: Resources/en.lproj and es.lproj hold the same files, and each gives the
#      title (DISTRIBUTION_TITLE in Localizable.strings).
#   8. The end-user scripts' language: tools/ui-lang.sh, run with a stub for defaults, picks the first of the
#      user's languages that is Spanish or English, as Installer does, and en if neither is listed; every
#      .command in the zip holds it verbatim and prints every message through msg, in English and Spanish,
#      and so do the test kit's scripts (each msg in both languages).
#   9. The instructions: the zip holds LEEME-INSTRUCCIONES.txt and README-INSTRUCTIONS.txt, each naming the
#      other and every command.
#  11. hwtest's prompts (tools/hwtest.sh, not in the package; checked here because make package is where the
#      tree's scripts are checked): its act() helper, run alone, prints the instruction first, `>>> <text>`,
#      then `    (waits up to <n> s for the change; <id>)`, from one printf; nothing else in hwtest prints a
#      `>>>` line; there's no gate or step list; every act call has a stable id; and every wait for a person
#      is 300 s or more (HWTEST_WAIT, HWTEST_GATE_WAIT, and any act given its own wait). The test kit's
#      act() (tools/kit/sl4kit.sh), the same in English and Spanish, and its waits 300 s by default.
#  12. CHANGELOG.md (not in the package; checked here so it can't regress): each entry is one line, never
#      hard-wrapped, and so is each sub-bullet: `grep -n '^  [^ -]' CHANGELOG.md` finds nothing (AGENTS.md,
#      "Docs"; review lens 12a).
# Prints PASS or FAIL for each check, and exits 1 if any failed.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PKG=${1:?usage: check-package.sh <package> [version] [zip]}
VERSION=${2:-$(tr -d '[:space:]' 2>/dev/null < "$ROOT/VERSION" || true)}
ZIP=${3:-$(dirname "$PKG")/Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip}
[ -n "$VERSION" ] || { echo "check-package.sh: no version: $ROOT/VERSION is missing or empty" >&2; exit 1; }
EXPECTED="$ROOT/Installer/package/payload.txt"
PKG_ID=com.pepelee.ranesl4.driver
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
FAILS=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; FAILS=$((FAILS + 1)); }

# Expand the package; the component package is the one inside it.
pkgutil --expand-full "$PKG" "$WORK/x"
COMP=$(find "$WORK/x" -maxdepth 1 -name '*.pkg' -type d)
[ "$(printf '%s\n' "$COMP" | wc -l | tr -d ' ')" = 1 ] && [ -n "$COMP" ] || { fail "the package holds one component package (found: ${COMP:-none})"; exit 1; }
P="$COMP/Payload"

# 1. The payload listing against the expected one.
pkgutil --payload-files "$PKG" | LC_ALL=C sort > "$WORK/payload.txt"
if diff -u "$EXPECTED" "$WORK/payload.txt" > "$WORK/payload.diff"; then
    pass "payload matches Installer/package/payload.txt ($(wc -l < "$WORK/payload.txt" | tr -d ' ') entries)"
else
    fail "payload differs from Installer/package/payload.txt (- expected, + built):"
    tail -n +3 "$WORK/payload.diff" | grep '^[-+]' | sed 's/^/    /'
fi

# 2. The receipt ID and the versions.
mark=$FAILS
info_attr() { xmllint --xpath "string(/pkg-info/@$1)" "$COMP/PackageInfo" 2>/dev/null || true; }
[ "$(info_attr identifier)" = "$PKG_ID" ] && pass "receipt ID $PKG_ID" || fail "receipt ID is '$(info_attr identifier)', not $PKG_ID"
[ "$(info_attr version)" = "$VERSION" ] && pass "package version $VERSION" || fail "package version is '$(info_attr version)', not $VERSION"
for plist in "Library/Audio/Plug-Ins/HAL/SL4Device.driver/Contents/Info.plist" \
             "Applications/SL 4 Control Panel.app/Contents/Info.plist"; do
    for key in CFBundleVersion CFBundleShortVersionString; do
        v=$(plutil -extract "$key" raw -o - "$P/$plist" 2>/dev/null || true)
        [ "$v" = "$VERSION" ] || fail "$plist: $key is '$v', not $VERSION"
    done
done
grep -q "version=\"$VERSION\"" "$WORK/x/Distribution" || fail "Distribution doesn't carry version $VERSION"
if grep -rl '@VERSION@' "$WORK/x/Distribution" "$WORK/x/Resources" >/dev/null 2>&1; then
    fail "@VERSION@ left in: $(grep -rl '@VERSION@' "$WORK/x/Distribution" "$WORK/x/Resources" | sed "s#^$WORK/x/##" | tr '\n' ' ')"
fi
file -b "$WORK/x/Resources/background.png" 2>/dev/null | grep -q '^PNG image' || fail "no installer background (Resources/background.png)"
[ "$FAILS" = "$mark" ] && pass "version $VERSION in the package, the driver, the app and the pages; the background is there"

# 3. Every Mach-O file: both architectures, macOS 12.0 (the app 13.0), a valid signature.
mark=$FAILS
n=0
APP="Applications/SL 4 Control Panel.app"
while IFS= read -r -d '' f; do
    file -b "$f" | grep -q 'Mach-O' || continue
    n=$((n + 1))
    rel=${f#"$P"/}
    archs=$(lipo -archs "$f" 2>/dev/null || true)
    for a in arm64 x86_64; do
        case " $archs " in *" $a "*) ;; *) fail "$rel: no $a slice (has: ${archs:-none})" ;; esac
    done
    want=12.0
    case "$rel" in "$APP"/*) want=13.0 ;; esac
    minos=$(vtool -show-build "$f" 2>/dev/null | awk '/minos/{print $2}' | sort -u | tr '\n' ' ')
    [ "$minos" = "$want " ] || fail "$rel: built for macOS ${minos:-unknown}, not $want"
    codesign --verify --strict "$f" 2>/dev/null || fail "$rel: no valid signature"
    for a in arm64 x86_64; do
        codesign -dv --arch "$a" "$f" >/dev/null 2>&1 || fail "$rel: its $a slice isn't signed"
    done
done < <(find "$P" -type f -print0)
DRV_BIN="$P/Library/Audio/Plug-Ins/HAL/SL4Device.driver/Contents/MacOS/SL4Device"
[ -f "$DRV_BIN" ] && [ "$(strings "$DRV_BIN" | grep -c 'DBG ' || true)" = 0 ] || fail "the driver isn't a release build (debug log lines in it)"
for b in "Library/Audio/Plug-Ins/HAL/SL4Device.driver" "Library/Frameworks/SL4Api.framework" "$APP"; do
    codesign --verify --deep --strict "$P/$b" 2>/dev/null || fail "$b: the bundle's signature isn't valid"
done
[ "$n" -gt 0 ] || fail "no Mach-O files in the payload"
[ "$FAILS" = "$mark" ] && pass "$n Mach-O files: arm64 and x86_64, macOS 12.0 (the app 13.0), both slices signed; the driver is a release build"

# 4. The stub kext's CFBundleVersion, by Serato's rule: split on '.', each part read as hex (its leading hex
# digits; none reads as 0), up to four parts, compared in order with 2.0.0b3 = (2, 0, 0xb3, 0). Serato also
# strips text after a space; a version with a space fails here rather than being guessed at.
serato_parts() {
    local IFS=. parts=() out="" i h
    read -ra parts <<< "$1"
    for i in 0 1 2 3; do
        h=$(printf '%s' "${parts[$i]:-}" | sed -E 's/^([0-9A-Fa-f]*).*/\1/')
        out+="$((16#${h:-0})) "
    done
    echo "$out"
}
at_least_2_0_0b3() {
    local -a have want
    read -ra have <<< "$(serato_parts "$1")"
    read -ra want <<< "$(serato_parts 2.0.0b3)"
    local i
    for i in 0 1 2 3; do
        [ "${have[$i]}" -gt "${want[$i]}" ] && return 0
        [ "${have[$i]}" -lt "${want[$i]}" ] && return 1
    done
    return 0
}
plist="$P/Library/Extensions/SL4.10.9.kext/Contents/Info.plist"
v=$(plutil -extract CFBundleVersion raw -o - "$plist" 2>/dev/null || true)
if [ -z "$v" ]; then
    fail "SL4.10.9.kext: no CFBundleVersion"
elif [[ "$v" == *" "* ]]; then
    fail "SL4.10.9.kext: CFBundleVersion '$v' has a space"
elif at_least_2_0_0b3 "$v"; then
    pass "SL4.10.9.kext: CFBundleVersion $v reads as ($(serato_parts "$v" | sed 's/ $//; s/ /, /g')), at least 2.0.0b3"
else
    fail "SL4.10.9.kext: CFBundleVersion $v reads as ($(serato_parts "$v" | sed 's/ $//; s/ /, /g')), older than 2.0.0b3"
fi

# 5. Every script parses.
mark=$FAILS
nscripts=0
while IFS= read -r -d '' s; do
    head -n 1 "$s" | grep -q '^#!.*sh' || continue
    nscripts=$((nscripts + 1))
    bash -n "$s" 2>"$WORK/err" || fail "bash -n ${s#"$ROOT"/}: $(cat "$WORK/err")"
    if head -n 1 "$s" | grep -q '^#! */bin/sh'; then
        sh -n "$s" 2>"$WORK/err" || fail "sh -n ${s#"$ROOT"/}: $(cat "$WORK/err")"
    fi
done < <(find "$ROOT/Installer" "$ROOT/tools" "$COMP/Scripts" -type f -print0)
[ "$FAILS" = "$mark" ] && pass "$nscripts scripts parse (bash -n, and sh -n for /bin/sh ones)"

# 6. The tools, the zip, and no firmware image anywhere.
mark=$FAILS
for t in sl4panel sl4dump sl4flash; do
    [ -f "$P/usr/local/bin/$t" ] || fail "/usr/local/bin/$t isn't in the package"
done
if [ -f "$ZIP" ]; then
    mkdir -p "$WORK/zip"
    unzip -q "$ZIP" -d "$WORK/zip"
    for f in Installer/Instalar-Rane-SL4.command Installer/Desinstalar-Rane-SL4.command Installer/Panel-Control-SL4.command \
             Installer/Diagnostico-Rane-SL4.command Installer/Pruebas-Rane-SL4.command \
             Installer/LEEME-INSTRUCCIONES.txt Installer/README-INSTRUCTIONS.txt Installer/RaneSL4-macOS-Universal.pkg \
             tools/firmware/extract-sl4-firmware.py tools/firmware/README.md tools/firmware/sl4-firmware-install.sh \
             tools/kit/sl4diag.sh tools/kit/sl4kit.sh; do
        [ -f "$WORK/zip/$f" ] || fail "the zip has no $f"
    done
    # The test kit: its version stamped in, and nothing in it that writes firmware.
    for f in "$WORK/zip/tools/kit"/*; do
        [ -f "$f" ] || continue
        grep -q '@VERSION@' "$f" && fail "the zip's ${f#"$WORK/zip/"} still says @VERSION@"
        grep -nE 'sl4flash|sl4dump|0x1[4-7a-bA-B]([^0-9a-fA-F]|$)' "$f" | grep -vE '^[0-9]+: *#' | grep -q . &&
            fail "the zip's ${f#"$WORK/zip/"} calls a firmware tool or names a firmware command"
    done
else
    fail "no zip at $ZIP"
fi
while IFS= read -r -d '' f; do
    case "$f" in *.bin) fail "a .bin file in the package or zip: ${f#"$WORK"/}"; continue ;; esac
    [ "$(head -c 12 "$f" 2>/dev/null)" = "Copyright 20" ] && fail "a firmware image in the package or zip: ${f#"$WORK"/}"
done < <(find "$P" "$WORK/zip" -type f -print0 2>/dev/null)
[ "$FAILS" = "$mark" ] && pass "sl4panel, sl4dump and sl4flash are in /usr/local/bin; the zip holds the commands, both instructions, the package, tools/firmware and the test kit (no firmware tool in it); no firmware image"

# 7. The installer's languages: en.lproj and es.lproj hold the same files, and each Localizable.strings gives
# the title Distribution names by its key. installer -pkginfo reads the title as Installer shows it, in this
# Mac's language; it installs nothing and runs no script.
check_lproj() {
    local mark=$FAILS R="$WORK/x/Resources" key lp t
    if [ -d "$R/en.lproj" ] && [ -d "$R/es.lproj" ]; then
        diff <(cd "$R/en.lproj" && find . -type f | LC_ALL=C sort) <(cd "$R/es.lproj" && find . -type f | LC_ALL=C sort) \
            > "$WORK/lproj.diff" || fail "en.lproj and es.lproj hold different files (< en, > es): $(grep '^[<>]' "$WORK/lproj.diff" | tr '\n' ' ')"
    else
        fail "the package has no Resources/en.lproj or no Resources/es.lproj"
    fi
    key=$(xmllint --xpath 'string(/installer-gui-script/title)' "$WORK/x/Distribution" 2>/dev/null || true)
    [ "$key" = DISTRIBUTION_TITLE ] || fail "Distribution's title is '$key', not the key DISTRIBUTION_TITLE"
    for lp in en es; do
        t=$(plutil -convert json -o - "$R/$lp.lproj/Localizable.strings" 2>/dev/null | plutil -extract DISTRIBUTION_TITLE raw -o - - 2>/dev/null || true)
        [ -n "$t" ] || fail "$lp.lproj/Localizable.strings doesn't give DISTRIBUTION_TITLE"
    done
    t=$(installer -pkginfo -pkg "$PKG" 2>/dev/null | head -n 1 || true)
    [ -n "$t" ] && [ "$t" != DISTRIBUTION_TITLE ] || fail "installer -pkginfo shows the title as '$t'"
    if [ "$FAILS" = "$mark" ]; then pass "en.lproj and es.lproj hold the same files, each with the title; installer shows '$t'"; fi
}
check_lproj

# 8. The end-user scripts' language. tools/ui-lang.sh picks es or en, run here with a stub for defaults (what
# `defaults read -g AppleLanguages` prints, and its exit status). Every .command in the zip holds it
# verbatim and prints only through msg, each message in English and Spanish. The scripts aren't run.
check_ui_lang() {
    local mark=$FAILS SNIP="$ROOT/tools/ui-lang.sh" stub="$WORK/stub" out rc want got f name n=0 bad calls ok
    # The snippet with each stubbed language list, under set -euo pipefail.
    mkdir -p "$stub"
    printf '%s\n' '#!/bin/bash' 'printf "%b" "$STUB_OUT"; exit "${STUB_RC:-0}"' > "$stub/defaults"
    chmod +x "$stub/defaults"
    while IFS='|' read -r out rc want; do
        got=$(STUB_OUT="$out" STUB_RC="$rc" PATH="$stub:$PATH" \
              bash -c 'set -euo pipefail; . "$1"; echo "$UI_LANG $(msg en es)"' _ "$SNIP" 2>&1 || true)
        [ "$got" = "$want $want" ] || fail "tools/ui-lang.sh: AppleLanguages '$out' (exit $rc) gives '$got', not '$want $want'"
    done <<'EOF'
(\n    "es-ES",\n    "en-GB"\n)\n|0|es
(\n    es\n)\n|0|es
(\n    "es-419"\n)\n|0|es
(\n    "en-GB",\n    "es-ES"\n)\n|0|en
(\n    fr\n)\n|0|en
(\n    de,\n    es\n)\n|0|es
(\n    fr,\n    "es-ES"\n)\n|0|es
(\n    de,\n    fr\n)\n|0|en
(\n    de,\n    "en-GB",\n    es\n)\n|0|en
(\n    es,\n    en\n)\n|0|es
|1|en
EOF
    # Each script: the snippet verbatim; outside it (comments dropped, continuation lines joined), echo only
    # for blank and ruled lines, no printf, read -p prompts from msg, and two non-empty strings to each msg.
    for f in "$WORK"/zip/Installer/*.command; do
        [ -f "$f" ] || continue
        n=$((n + 1))
        name=${f##*/}
        sed -n '/^# >>> ui-lang/,/^# <<< ui-lang/p' "$f" | cmp -s - "$SNIP" || fail "$name doesn't hold tools/ui-lang.sh verbatim"
        sed '/^# >>> ui-lang/,/^# <<< ui-lang/d' "$f" | { grep -v '^[[:space:]]*#' || true; } \
            | awk '{ line = line $0 } /\\$/ { sub(/\\$/, "", line); next } { print line; line = "" }' > "$WORK/logical"
        bad=$(grep -nE '^[[:space:]]*(echo|printf)([[:space:]]|$)' "$WORK/logical" \
              | grep -vE '^[0-9]+:[[:space:]]*echo([[:space:]]+"[=[:space:]]*")?[[:space:]]*$' || true)
        bad+=$(grep -nE '(^|[[:space:]])read[[:space:]].*-p[[:space:]]' "$WORK/logical" | grep -v '"\$(msg ' || true)
        [ -z "$bad" ] || fail "$name prints text not through msg: $(printf '%s' "$bad" | tr '\n' ' ')"
        calls=$({ grep -oE '(^|[^[:alnum:]_])msg([[:space:]]|$)' "$WORK/logical" || true; } | wc -l | tr -d ' ')
        ok=$({ grep -oE '(^|[^[:alnum:]_])msg[[:space:]]+"([^"\\]|\\.)+"[[:space:]]+"([^"\\]|\\.)+"' "$WORK/logical" || true; } | wc -l | tr -d ' ')
        [ "$calls" = "$ok" ] || fail "$name: $((calls - ok)) of its $calls msg calls don't give an English and a Spanish string"
    done
    [ "$n" -gt 0 ] || fail "no .command in the zip's Installer folder"
    # The test kit's scripts, in the zip: the snippet verbatim, and every msg in both languages.
    for f in "$WORK/zip/tools/kit/sl4diag.sh" "$WORK/zip/tools/kit/sl4kit.sh"; do
        [ -f "$f" ] || continue
        n=$((n + 1))
        name=${f#"$WORK"/}
        sed -n '/^# >>> ui-lang/,/^# <<< ui-lang/p' "$f" | cmp -s - "$SNIP" || fail "$name doesn't hold tools/ui-lang.sh verbatim"
        sed '/^# >>> ui-lang/,/^# <<< ui-lang/d' "$f" | { grep -v '^[[:space:]]*#' || true; } \
            | awk '{ line = line $0 } /\\$/ { sub(/\\$/, "", line); next } { print line; line = "" }' > "$WORK/logical"
        calls=$({ grep -oE '(^|[^[:alnum:]_])msg([[:space:]]|$)' "$WORK/logical" || true; } | wc -l | tr -d ' ')
        ok=$({ grep -oE '(^|[^[:alnum:]_])msg[[:space:]]+"([^"\\]|\\.)+"[[:space:]]+"([^"\\]|\\.)+"' "$WORK/logical" || true; } | wc -l | tr -d ' ')
        [ "$calls" = "$ok" ] || fail "$name: $((calls - ok)) of its $calls msg calls don't give an English and a Spanish string"
    done
    if [ "$FAILS" = "$mark" ]; then pass "tools/ui-lang.sh picks the user's first language of es and en, as Installer does; the $n commands and test kit scripts hold it and give every message in both"; fi
}
check_ui_lang

# 9. The instructions: the zip holds them in Spanish (LEEME-INSTRUCCIONES.txt) and English
# (README-INSTRUCTIONS.txt), and each names the other and every command in the zip, so a reader of either
# finds the Spanish-named commands.
check_instructions() {
    local mark=$FAILS I="$WORK/zip/Installer" doc f
    for doc in LEEME-INSTRUCCIONES.txt README-INSTRUCTIONS.txt; do
        if [ ! -s "$I/$doc" ]; then
            fail "the zip has no Installer/$doc"
            continue
        fi
        for f in "$I"/*.command "$I/LEEME-INSTRUCCIONES.txt" "$I/README-INSTRUCTIONS.txt"; do
            [ -f "$f" ] || continue
            [ "${f##*/}" = "$doc" ] || grep -qF "${f##*/}" "$I/$doc" || fail "$doc doesn't name ${f##*/}"
        done
    done
    if [ "$FAILS" = "$mark" ]; then pass "the zip holds the instructions in Spanish and English, each naming the other and every command"; fi
}
check_instructions

# 11. hwtest's prompts: the shared format (docs/TEST-DESIGN.md, goals 2, 5 to 7), from its one helper, and no wait
# for a person shorter than 300 s. act() is taken out of the script and run alone; nothing else of hwtest runs.
check_hwtest_prompts() {
    local mark=$FAILS H="$ROOT/tools/hwtest.sh" out body n w calls old
    out=$(WAIT_S=300; eval "$(sed -n '/^act() {/,/^}/p' "$H")"; act phys.check "Do a step." 900; act phys.check.default "Do another step.")
    n=$(printf '%s\n' "$out" | wc -l | tr -d ' ')
    [ "$n" = 4 ] || fail "hwtest's act() printed $n lines for two prompts, not 4"
    # The instruction first: ">>> <text>", nothing in brackets before it.
    printf '%s\n' "$out" | sed -n '1p;3p' | grep -vqE '^>>> [^[ ].*[^ ]$' && fail "hwtest's act() prints a prompt that doesn't lead with the instruction: $(printf '%s' "$out" | head -1)"
    # Then the wait and the step id, as given (the default wait is HWTEST_WAIT's).
    [ "$(printf '%s\n' "$out" | sed -n 2p)" = "    (waits up to 900 s for the change; phys.check)" ] &&
    [ "$(printf '%s\n' "$out" | sed -n 4p)" = "    (waits up to 300 s for the change; phys.check.default)" ] ||
        fail "hwtest's act() doesn't print '    (waits up to <n> s for the change; <id>)' after its instruction: $(printf '%s\n' "$out" | sed -n 2p)"
    # Both lines from one printf, so they go out whole and at once (goal 6).
    body=$(sed -n '/^act() {/,/^}/p' "$H")
    [ "$(printf '%s\n' "$body" | grep -oE '(^|[^a-z])printf ' | wc -l | tr -d ' ')" = 1 ] || fail "hwtest's act() prints its two lines with more than one printf"
    grep -nE '>>>' "$H" | grep -vE "^[0-9]+:#|printf '>>> %s" >/dev/null && fail "hwtest prints a '>>>' line outside act(): $(grep -nE '>>>' "$H" | grep -vE "^[0-9]+:#|printf '>>> %s" | head -1)"
    # No up-front list and no Enter gate (goal 2): the first step's own wait is the gate.
    old=$(grep -nE 'PROMPT|ack_wait|READY_FILE|HWTEST_AT_BOX|physical_plan|at_box_gate|read -r -t' "$H" | grep -vE '^[0-9]+: *#' || true)
    [ -z "$old" ] || fail "hwtest still has the old gate or prompt format: $(printf '%s\n' "$old" | head -1)"
    # The prompt ids at every call of act.
    calls=$(grep -oE '^ *act [^ ]+' "$H" | awk '{ print $2 }' || true)
    [ -n "$calls" ] || fail "hwtest calls act() nowhere"
    printf '%s\n' "$calls" | grep -vqE '^[a-z0-9._-]+$' && fail "hwtest has an act() id that isn't a stable id: $(printf '%s\n' "$calls" | grep -vE '^[a-z0-9._-]+$' | head -1)"
    for w in $(sed -nE 's/.*HWTEST_(GATE_)?WAIT:-([0-9]+).*/\2/p' "$H") $(grep -E '^ *act ' "$H" | grep -oE '" [0-9]+( |$)' | tr -d '" '); do
        [ "$w" -ge 300 ] || fail "hwtest waits $w s for a person: under 300 s"
    done
    # The test kit's prompts (tools/kit/sl4kit.sh), in each language: the same two lines from its act(), each
    # language's from one printf; no '>>>' line printed elsewhere; and 300 s for a person unless a test says less.
    local K="$ROOT/tools/kit/sl4kit.sh" lang want
    for lang in en es; do
        out=$(UI_LANG=$lang; eval "$(sed -n '/^act() {/,/^}/p' "$K")"
              act kit.check 300 change "Do a step." "Haz un paso."; act kit.ask 300 answer "Answer." "Responde.")
        if [ $lang = en ]; then
            want=$'>>> Do a step.\n    (waits up to 300 s for the change; kit.check)\n>>> Answer.\n    (waits up to 300 s for your answer; kit.ask)'
        else
            want=$'>>> Haz un paso.\n    (espera hasta 300 s el cambio; kit.check)\n>>> Responde.\n    (espera hasta 300 s tu respuesta; kit.ask)'
        fi
        [ "$out" = "$want" ] || fail "the kit's act() in $lang doesn't print the instruction, then its wait and id: $(printf '%s\n' "$out" | head -2 | tr '\n' '|')"
    done
    [ "$(sed -n '/^act() {/,/^}/p' "$K" | grep -oE '(^|[^a-z])printf ' | wc -l | tr -d ' ')" = 2 ] || fail "the kit's act() doesn't print each language's prompt with one printf"
    grep -nE '>>>' "$K" | grep -vE "^[0-9]+:#|printf '>>> %s" >/dev/null && fail "the kit prints a '>>>' line outside act()"
    grep -q 'WAIT_S=${SL4KIT_WAIT_S:-300}' "$K" || fail "the kit's waits for a person aren't 300 s by default"
    if [ "$FAILS" = "$mark" ]; then pass "hwtest's and the kit's prompts: the instruction first, then its wait and id, from one printf in act(); $(printf '%s\n' "$calls" | wc -l | tr -d ' ') hwtest act calls with stable ids; no gate or step list; every wait 300 s or more"; fi
}
check_hwtest_prompts

# 12. The CHANGELOG: one line per entry and per sub-bullet, never hard-wrapped.
check_changelog() {
    local wrapped
    wrapped=$(grep -n '^  [^ -]' "$ROOT/CHANGELOG.md" || true)
    if [ -n "$wrapped" ]; then
        fail "CHANGELOG.md has hard-wrapped entries ($(printf '%s\n' "$wrapped" | wc -l | tr -d ' ') lines, each entry is one line): $(printf '%s\n' "$wrapped" | head -n 3 | cut -c1-60 | tr '\n' ' ')"
    else
        pass "CHANGELOG.md: every entry and sub-bullet one line ($(grep -cE '^ *- ' "$ROOT/CHANGELOG.md") of them)"
    fi
}
check_changelog

if [ "$FAILS" = 0 ]; then echo "check-package: PASS"; else echo "check-package: FAIL ($FAILS)"; exit 1; fi
