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
#      too, build-app.sh's -target), and a valid signature; the driver is a release build (no debug log
#      lines).
#   4. The stub kext's CFBundleVersion (SL4.10.9.kext, Info.plist only, where Serato DJ Pro 2.5.5 looks for
#      Rane's kext) passes Serato's version check: at least 2.0.0b3, with each dotted part read as hex.
#   5. /bin/bash -n passes on every script in Installer/, tools/ and the package (and sh -n on /bin/sh ones):
#      macOS's own bash, 3.2, which a tester's Terminal runs, whatever bash is first on this Mac's PATH. (A
#      newer bash parses a case pattern without its opening parenthesis inside $(...); 3.2 doesn't.) And no
#      script has a single quote in the word of a ${NAME:-word} expansion (the operators - = ? +, each with or
#      without the colon), before any double quote in that word: 3.2 reads it as an opening quote and pairs it
#      with a later one, so the script can still parse, as something else. In a double-quoted part of the word
#      it is literal, and in a $(...) in the word 3.2 reads it right: both are allowed. A stand-in script's three
#      such lines must be found, and nothing else in it.
#   6. The tools: sl4panel, sl4dump and sl4flash are in /usr/local/bin; the zip holds the commands, the
#      instructions and the package, tools/firmware's extractor, README and install script, and the test kit
#      and the diagnostic (tools/kit), with their version stamped in and no firmware tool or command in them
#      (check 14 checks it holds nothing else); and neither the package nor the zip holds a firmware image (a
#      .bin file, or any file starting with Rane's image header, "Copyright 20").
#   7. The installer's languages: Resources/en.lproj and es.lproj hold the same files, and each gives the
#      title (DISTRIBUTION_TITLE in Localizable.strings).
#   8. The end-user scripts' language: the ui-lang snippet, the same in every copy, takes UI_LANG from the
#      environment, es only when it is es and en otherwise (unset, en, es_ES, fr), under set -u, and exports
#      it; every English .command in the zip but Diagnostic-Capture.command holds it and prints every message
#      through msg, in English and Spanish; Diagnostic-Capture.command, English only, sets UI_LANG=en and
#      has no msg; the test kit's scripts (tools/kit, in the zip) hold the snippet and give every msg both
#      languages (the diagnostic's report, which stays English, it writes with printf).
#   9. The instructions: README.txt names every English command and Español/LEEME.txt, and its first lines
#      point to Español; Español/LEEME.txt names every Spanish command, Diagnostic-Capture.command and
#      README.txt.
#  11. hwtest's prompts (tools/hwtest.sh, not in the package; checked here because make package is where the
#      tree's scripts are checked): its act() helper, run alone, prints the instruction first, `>>> <text>`,
#      then `    (waits up to <n> s for the change; <id>)`, from one printf; nothing else in hwtest prints a
#      `>>>` line but the one that ends the steps at the box, ">>> That's all the steps at the box."; there's
#      no gate or step list; every act call has a stable id; and every wait for a person
#      is 300 s or more (HWTEST_WAIT, HWTEST_GATE_WAIT, and any act given its own wait). Its dividers are
#      `  == Step N. <name> (<time>)`, numbered from 1 in order, and `  == summary (...)`, indented two spaces
#      (validate's are `--- Phase M.` and `== <group>`), and its header names the step with the steps at the
#      box. The test kit's
#      act() (tools/kit/sl4kit.sh), the same in English and Spanish, and its waits 300 s by default. hwtest's
#      record(), the kit's record() and validate's result() return 0, with and without a progress label open, so
#      a caller's `cond && record PASS ... || record FAIL ...` records one result, not two; and validate's summary
#      prints a hwtest result whose detail holds a "|" (a command) whole, in "Failed:" and "Not tested:".
#      Every name hwtest records a result under is in tools/hwtest-tests.txt, the record names the four
#      drivers share: each literal one, and each value of a variable it records under ($t from its SKIP
#      loops and PHYSICAL_TESTS, $name); the list has no name twice and gives each a capability its header
#      defines; and a stand-in hwtest with an unlisted name fails.
#  12. CHANGELOG.md (not in the package; checked here so it can't regress): each entry is one line, never
#      hard-wrapped, and so is each sub-bullet: `grep -n '^  [^ -]' CHANGELOG.md` finds nothing (AGENTS.md,
#      "Docs"; review lens 12a).
#  13. The zip's .command launchers start with no screen to clear: each one's screen clear is `clear 2>/dev/null
#      || true`, and its lines up to it, run alone (the language snippet and the clear: nothing that installs or
#      removes anything), get past it with TERM=dumb and with no TERM. A bare clear exits 1 there, and under the
#      install and uninstall commands' set -e it stopped them before they printed or did anything. The cut that
#      runs ends at the clear's line number and is refused if it would run sudo, installer, pkgutil, rm,
#      launchctl or killall; stand-ins check that a bare clear ends it at the clear and that both refusals work.
#      And they end with exit status 0 at the end of input: a closing "Press Return" read is `read ... || true`.
#      Every bash a launcher runs is /bin/bash, macOS's own (3.2), never the first bash on PATH (a tester's
#      Homebrew bash 5 would run what these checks never did); the checks here run /bin/bash too.
#  14. The zip's layout: one folder, Rane-SL4-Installer, holding exactly the English commands (Install,
#      Uninstall, Control-Panel, Test-Kit, Diagnostic-Capture), README.txt, the package, Español/ (LEEME.txt
#      and Instalar, Desinstalar, Panel-de-Control and Pruebas),
#      tools/kit/sl4diag.sh and sl4kit.sh, and the committed tools/firmware; names byte for byte (Español in
#      NFC). Each Español/ command is three lines, its shebang, one comment and `UI_LANG=es exec /bin/bash` on
#      its English twin in the folder above, resolved from its own path, and is executable; each one, run from a
#      folder whose path has a space with a stand-in twin, runs that twin with UI_LANG=es.
#  15. The shared phrases (docs/PHRASES.md): no file git tracks holds a phrase from its retired list (the
#      `- "<text>"` lines after its "retired:" comment), case ignored, but docs/PHRASES.md, CHANGELOG.md and
#      UPSTREAM.md (or docs/UPSTREAM.md), which quote history. A phrase wrapped onto the next line is found
#      too: each line is joined to the next, that one's comment marker and indent dropped. Each hit is printed
#      as file:line, the line it starts on.
#  16. The files the four drivers share (tools/shared.txt, itself the same in all four): each one listed for this
#      driver has the md5 its line gives, of the whole file, of what's outside its device block, or of its
#      ui-lang snippet; and each device block sets the names its keys line gives. A shared file changed here
#      fails until its line changes, and the line changes in all four, with the file.
#  17. No file git tracks cites a source or doc file by line number: `file.m:<n>`, `file.md:<n>-<m>`, `#L<n>`,
#      "`file.m`, line <n>", "lines <n>-<m> of `file.md`", "(:<n>)". Line numbers go stale when the file above them
#      changes; a reference anchors on a marker a search finds instead: a heading, a bug catalogue entry, a
#      function or key name, or a quoted string. UPSTREAM.md (or docs/UPSTREAM.md) quotes history and is left
#      out, as commit messages and pull request descriptions are. LINE_CITE_ALLOW lists the lines that are test
#      data (a path and a text on the line), and a stand-in's lines marked F must be found, and none marked N.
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
TOPNAME=Rane-SL4-Installer                            # the zip's one folder (Installer/build-pkg.sh)
SLUG=sl4                                              # this driver in tools/shared.txt's lists and file names (check 16)
TOP="$WORK/zip/$TOPNAME"
ES=Español                                            # NFC, as build-pkg.sh writes it and check 14 checks
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; FAILS=$((FAILS + 1)); }

# Expand the package; the component package is the one inside it.
pkgutil --expand-full "$PKG" "$WORK/x"
COMP=$(find "$WORK/x" -maxdepth 1 -name '*.pkg' -type d)
[ "$(printf '%s\n' "$COMP" | wc -l | tr -d ' ')" = 1 ] && [ -n "$COMP" ] || { fail "the package holds one component package (found: ${COMP:-none})"; exit 1; }
P="$COMP/Payload"
if [ -f "$ZIP" ]; then
    mkdir -p "$WORK/zip"
    unzip -q "$ZIP" -d "$WORK/zip"
else
    fail "no zip at $ZIP"
fi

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

# 3. Every Mach-O file: both architectures, macOS 12.0, a valid signature.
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
    minos=$(vtool -show-build "$f" 2>/dev/null | awk '/minos/{print $2}' | sort -u | tr '\n' ' ')
    [ "$minos" = "12.0 " ] || fail "$rel: built for macOS ${minos:-unknown}, not 12.0"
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
[ "$FAILS" = "$mark" ] && pass "$n Mach-O files: arm64 and x86_64, macOS 12.0, both slices signed; the driver is a release build"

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

# 5. Every script parses, in macOS's own bash.
# quote_in_expansion <script>: its lines, numbered, with a single quote in a ${NAME:-word} expansion's word before
# any double quote there (comment lines aside), which bash 3.2 reads as an opening quote. Each $(...) on a line
# (the innermost first, to the outermost) stands as $_ first: bash 3.2 reads a quote inside one right.
quote_in_expansion() {
    sed -E -e ':a' -e 's/\$\([^()]*\)/$_/' -e 'ta' "$1" |
        grep -nE "\\\$\{[A-Za-z_][A-Za-z0-9_]*:?[-=?+][^}\"]*'" | grep -vE '^[0-9]+:[[:space:]]*#'
}
mark=$FAILS
nscripts=0
while IFS= read -r -d '' s; do
    head -n 1 "$s" | grep -q '^#!.*sh' || continue
    nscripts=$((nscripts + 1))
    /bin/bash -n "$s" 2>"$WORK/err" || fail "/bin/bash -n ${s#"$ROOT"/}: $(cat "$WORK/err")"
    if head -n 1 "$s" | grep -q '^#! */bin/sh'; then
        sh -n "$s" 2>"$WORK/err" || fail "sh -n ${s#"$ROOT"/}: $(cat "$WORK/err")"
    fi
    quote_in_expansion "$s" > "$WORK/quote" &&
        fail "${s#"$ROOT"/}: a single quote in an expansion's word, which macOS's bash reads as an opening quote (put the word's text in double quotes): $(cut -c1-120 "$WORK/quote" | tr '\n' ' ')"
done < <(find "$ROOT/Installer" "$ROOT/tools" "$COMP/Scripts" -type f -print0)
# The stand-in: lines 2, 3 and 9 must be found; a double-quoted word, a comment, a word with no quote, and quotes
# inside a $(...) in the word (nested too, and line 10, a record line from the SL 3's kit) must not.
q="'"
printf '%s\n' '#!/bin/bash' ": \"\${X?it${q}s gone}\"" "echo \"\${y:-the box${q}s}\"" "r=\${r:-\"it isn${q}t\"}" \
    "# \"\${X?it${q}s}\" in a comment" 'echo "${y:+fine}"' \
    "echo \"\${a:-\$(printf ${q}%s${q} \"\$b\")}\"" "x=\${a:-\${b:-\$(echo \$(printf ${q}%s${q} deep))}}" \
    "echo \"\${a:-\$(printf ${q}%s${q} hi) it${q}s}\"" > "$WORK/quote-standin.sh"
cat >> "$WORK/quote-standin.sh" <<'EOF'
record DONE guided.serato SERATO-01 "Serato played $(( $(date +%s) - s0 )) s; gaps: $n${gaps:+ ($(printf '%s' "$gaps" | head -3 | tr '\n' ';'))}"
EOF
found=$(quote_in_expansion "$WORK/quote-standin.sh" | cut -d: -f1 | tr '\n' ' ')
[ "$found" = "2 3 9 " ] || fail "check 5's quote rule finds lines '$found' of its stand-in, not '2 3 9 '"
[ "$FAILS" = "$mark" ] && pass "$nscripts scripts parse (/bin/bash -n, macOS's bash $(/bin/bash -c 'echo ${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}'), and sh -n for /bin/sh ones), with no single quote in an expansion's word; a stand-in's three are found"

# 6. The tools, the zip, and no firmware image anywhere.
mark=$FAILS
for t in sl4panel sl4dump sl4flash; do
    [ -f "$P/usr/local/bin/$t" ] || fail "/usr/local/bin/$t isn't in the package"
done
if [ -d "$WORK/zip" ]; then
    for f in Install.command Uninstall.command Control-Panel.command Test-Kit.command Diagnostic-Capture.command \
             README.txt RaneSL4-macOS-Universal.pkg "$ES/LEEME.txt" \
             tools/firmware/extract-sl4-firmware.py tools/firmware/README.md tools/firmware/sl4-firmware-install.sh \
             tools/kit/sl4diag.sh tools/kit/sl4kit.sh; do
        [ -f "$TOP/$f" ] || fail "the zip has no $TOPNAME/$f"
    done
    # The test kit and the diagnostic: their version stamped in, and nothing in them that writes firmware.
    for f in "$TOP/tools/kit"/*; do
        [ -f "$f" ] || continue
        grep -q '@VERSION@' "$f" && fail "the zip's ${f#"$WORK/zip/"} still says @VERSION@"
        grep -nE 'sl4flash|sl4dump|0x1[4-7a-bA-B]([^0-9a-fA-F]|$)' "$f" | grep -vE '^[0-9]+: *#' | grep -q . &&
            fail "the zip's ${f#"$WORK/zip/"} calls a firmware tool or names a firmware command"
    done
fi
while IFS= read -r -d '' f; do
    case "$f" in *.bin) fail "a .bin file in the package or zip: ${f#"$WORK"/}"; continue ;; esac
    [ "$(head -c 12 "$f" 2>/dev/null)" = "Copyright 20" ] && fail "a firmware image in the package or zip: ${f#"$WORK"/}"
done < <(find "$P" "$WORK/zip" -type f -print0 2>/dev/null)
[ "$FAILS" = "$mark" ] && pass "sl4panel, sl4dump and sl4flash are in /usr/local/bin; the zip holds the commands, the instructions, the package, tools/firmware and the test kit and diagnostic (no firmware tool in them); no firmware image"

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

# 8. The end-user scripts' language. The ui-lang snippet takes UI_LANG from the environment (es when an
# Español/ command runs its twin, en otherwise), checked here from Install.command's copy, which every other copy
# must equal. Every English .command but Diagnostic-Capture.command holds it and prints only through msg, each
# message in English and Spanish; Diagnostic-Capture.command is English only. The scripts aren't run.
snippet() { sed -n '/^# >>> ui-lang/,/^# <<< ui-lang/p' "$1"; }
check_ui_lang() {
    local mark=$FAILS SNIP="$WORK/ui-lang.sh" in want got f name n=0 dc=0 bad calls ok
    snippet "$TOP/Install.command" > "$SNIP" 2>/dev/null || true
    if [ ! -s "$SNIP" ]; then fail "Install.command holds no ui-lang snippet"; return; fi
    # The snippet with each UI_LANG, under set -euo pipefail ("-" for unset); what it exports.
    while IFS='|' read -r in want; do
        if [ "$in" = - ]; then
            got=$(env -u UI_LANG /bin/bash -c 'set -euo pipefail; . "$1"; echo "$UI_LANG $(msg en es) $(/bin/bash -c '\''echo $UI_LANG'\'')"' _ "$SNIP" 2>&1 || true)
        else
            got=$(UI_LANG="$in" /bin/bash -c 'set -euo pipefail; . "$1"; echo "$UI_LANG $(msg en es) $(/bin/bash -c '\''echo $UI_LANG'\'')"' _ "$SNIP" 2>&1 || true)
        fi
        [ "$got" = "$want $want $want" ] || fail "the ui-lang snippet: UI_LANG '$in' gives '$got', not '$want $want $want'"
    done <<'EOF'
-|en
|en
en|en
es|es
es_ES|en
fr|en
EOF
    # Each English script: the snippet as Install.command's; outside it (comments dropped, continuation lines
    # joined), echo only for blank and ruled lines, no printf, read -p prompts from msg, and two non-empty strings
    # to each msg. Diagnostic-Capture.command instead: English only, UI_LANG=en, no snippet and no msg.
    for f in "$TOP"/*.command; do
        [ -f "$f" ] || continue
        name=${f##*/}
        if [ "$name" = Diagnostic-Capture.command ]; then
            dc=$((dc + 1))
            grep -qx 'export UI_LANG=en' "$f" || fail "$name doesn't set UI_LANG=en"
            grep -qE '(^|[^[:alnum:]_])msg([[:space:]]|$)|ui-lang' "$f" && fail "$name, English only, has a msg or the ui-lang snippet"
            continue
        fi
        n=$((n + 1))
        snippet "$f" | cmp -s - "$SNIP" || fail "$name's ui-lang snippet isn't Install.command's"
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
    [ $((n + dc)) -gt 0 ] || fail "no .command at the top of the zip's $TOPNAME folder"
    # The test kit and the diagnostic, in the zip: the snippet, and every msg in both languages.
    for f in "$TOP/tools/kit/sl4diag.sh" "$TOP/tools/kit/sl4kit.sh"; do
        [ -f "$f" ] || continue
        n=$((n + 1))
        name=${f#"$WORK"/}
        snippet "$f" | cmp -s - "$SNIP" || fail "$name's ui-lang snippet isn't Install.command's"
        sed '/^# >>> ui-lang/,/^# <<< ui-lang/d' "$f" | { grep -v '^[[:space:]]*#' || true; } \
            | awk '{ line = line $0 } /\\$/ { sub(/\\$/, "", line); next } { print line; line = "" }' > "$WORK/logical"
        calls=$({ grep -oE '(^|[^[:alnum:]_])msg([[:space:]]|$)' "$WORK/logical" || true; } | wc -l | tr -d ' ')
        ok=$({ grep -oE '(^|[^[:alnum:]_])msg[[:space:]]+"([^"\\]|\\.)+"[[:space:]]+"([^"\\]|\\.)+"' "$WORK/logical" || true; } | wc -l | tr -d ' ')
        [ "$calls" = "$ok" ] || fail "$name: $((calls - ok)) of its $calls msg calls don't give an English and a Spanish string"
    done
    if [ "$FAILS" = "$mark" ]; then pass "the ui-lang snippet speaks Spanish only with UI_LANG=es and exports it; the English commands and the test kit's scripts, $n files, hold it (Diagnostic-Capture.command is English only) and give every message in both"; fi
}
check_ui_lang

# 9. The instructions: README.txt (English, at the top) names every English command and Español/LEEME.txt, and
# says in its first lines where the Spanish is; Español/LEEME.txt names every Spanish command beside it,
# Diagnostic-Capture.command (English only, in the folder above) and README.txt. So a reader of either finds
# every command.
check_instructions() {
    local mark=$FAILS f
    if [ ! -s "$TOP/README.txt" ] || [ ! -s "$TOP/$ES/LEEME.txt" ]; then
        fail "the zip has no README.txt or no $ES/LEEME.txt"
        return
    fi
    for f in "$TOP"/*.command "$ES/LEEME.txt"; do
        grep -qF "${f##"$TOP"/}" "$TOP/README.txt" || fail "README.txt doesn't name ${f##"$TOP"/}"
    done
    head -n 10 "$TOP/README.txt" | grep -qF "$ES" || fail "README.txt's first lines don't point to $ES"
    for f in "$TOP/$ES"/*.command "$TOP/Diagnostic-Capture.command" "$TOP/README.txt"; do
        grep -qF "${f##*/}" "$TOP/$ES/LEEME.txt" || fail "$ES/LEEME.txt doesn't name ${f##*/}"
    done
    if [ "$FAILS" = "$mark" ]; then pass "README.txt and $ES/LEEME.txt each name every command in their language, and each other"; fi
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
    # Nothing else prints a '>>>' line but the one that ends the steps at the box, which waits for nothing.
    local other="^[0-9]+:#|printf '>>> %s|^[0-9]+: *echo \">>> That's all the steps at the \\\$UNIT\.\"$"
    grep -nE '>>>' "$H" | grep -vE "$other" >/dev/null && fail "hwtest prints a '>>>' line outside act(): $(grep -nE '>>>' "$H" | grep -vE "$other" | head -1)"
    [ "$(grep -cE '^ *echo ">>> That'"'"'s all the steps at the \$UNIT\."$' "$H")" = 1 ] || fail "hwtest doesn't end its steps at the box with one '>>> That's all the steps at the \$UNIT.' line"
    # No up-front list and no Return gate (goal 2): the first step's own wait is the gate.
    old=$(grep -nE 'PROMPT|ack_wait|READY_FILE|HWTEST_AT_BOX|physical_plan|at_box_gate|read -r -t' "$H" | grep -vE '^[0-9]+: *#' || true)
    [ -z "$old" ] || fail "hwtest still has the old gate or prompt format: $(printf '%s\n' "$old" | head -1)"
    # The prompt ids at every call of act.
    calls=$(grep -oE '^ *act [^ ]+' "$H" | awk '{ print $2 }' || true)
    [ -n "$calls" ] || fail "hwtest calls act() nowhere"
    printf '%s\n' "$calls" | grep -vqE '^[a-z0-9._-]+$' && fail "hwtest has an act() id that isn't a stable id: $(printf '%s\n' "$calls" | grep -vE '^[a-z0-9._-]+$' | head -1)"
    for w in $(sed -nE 's/.*HWTEST_(GATE_)?WAIT:-([0-9]+).*/\2/p' "$H") $(grep -E '^ *act ' "$H" | grep -oE '" [0-9]+( |$)' | tr -d '" '); do
        [ "$w" -ge 300 ] || fail "hwtest waits $w s for a person: under 300 s"
    done
    # Its dividers, indented two spaces so they can't be taken for validate's: `  == Step N. <name> (<time>)`,
    # numbered from 1 in order, and `  == summary (...)`. Its header names the step with the steps at the box, in
    # one line of the source (the shared body's; its times come from the device block). "box" or "mixer" is the
    # device block's UNIT, written $UNIT in the divider and the header.
    local divs steps atbox unit
    unit=$(sed -n '/^# =====/,/^# =====/p' "$H" | sed -nE 's/^UNIT=([a-z]+) .*/\1/p')
    case "$unit" in box | mixer) ;; *) fail "hwtest's device block sets no UNIT of box or mixer: '$unit'" ;; esac
    divs=$(grep -nE '^ *echo " *==' "$H" || true)
    [ -n "$divs" ] || fail "hwtest prints no dividers"
    printf '%s\n' "$divs" | grep -vqE '^[0-9]+: *echo "  == (Step [0-9]+\. [^ ].* \(\$\(date \+%H:%M:%S\)\)|summary \(.*\))"$' &&
        fail "hwtest has a divider that isn't '  == Step N. <name> (<time>)' or '  == summary (...)': $(printf '%s\n' "$divs" | grep -vE '^[0-9]+: *echo "  == (Step [0-9]+\. [^ ].* \(\$\(date \+%H:%M:%S\)\)|summary \(.*\))"$' | head -1)"
    steps=$(printf '%s\n' "$divs" | grep -oE '== Step [0-9]+' | grep -oE '[0-9]+$' | tr '\n' ' ')
    [ "$steps" = "$(seq 1 $(printf '%s' "$steps" | wc -w) | tr '\n' ' ')" ] || fail "hwtest's steps aren't numbered 1, 2, ... in order: $steps"
    atbox=$(printf '%s\n' "$divs" | grep -oE '== Step [0-9]+\. steps at the \$UNIT' | grep -oE '[0-9]+' || true)
    if [ -z "$atbox" ]; then fail "hwtest has no '  == Step N. steps at the \$UNIT' divider"
    else
        [ "$(grep -cE "The steps at the \\\$UNIT come last, in step $atbox, " "$H")" = 1 ] ||
            fail "hwtest's header doesn't say in one line of its source that the steps at the $unit are in step $atbox"
    fi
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
    if [ "$FAILS" = "$mark" ]; then pass "hwtest's and the kit's prompts: the instruction first, then its wait and id, from one printf in act(); $(printf '%s\n' "$calls" | wc -l | tr -d ' ') hwtest act calls with stable ids; no gate or step list; every wait 300 s or more; $(printf '%s\n' "$steps" | wc -w | tr -d ' ') indented steps, the steps at the $unit in step $atbox, named in one header line"; fi
}
check_hwtest_prompts

# 11, continued. The record names: every name hwtest records under is in tools/hwtest-tests.txt, the list the four
# drivers share. hwtest_record_names <hwtest> prints each name it records under, one a line: the literal ones, and
# the values of the variables it records under ($t, from its SKIP loops' lists and PHYSICAL_TESTS; $name, from its
# assignments). A record under any other variable prints "?<variable>", which no list holds.
hwtest_record_names() {
    local h=$1
    # The literal names, and the variables.
    grep -oE '(^|[^[:alnum:]_])record (PASS|FAIL|SKIP) "[^"]*"' "$h" | sed -E 's/.*record (PASS|FAIL|SKIP) "//; s/"$//' |
        while IFS= read -r n; do
            case "$n" in
                '$t'|'$name') ;;
                *'$'*) printf '?%s\n' "$n" ;;
                *) printf '%s\n' "$n" ;;
            esac
        done
    # $t: the quoted strings of every `for t in "..."` list and of PHYSICAL_TESTS.
    { grep -E '^ *for t in "[^$]' "$h" | sed -E 's/^ *for t in //; s/; *do.*$//'
      grep -E 'PHYSICAL_TESTS\+?=\(' "$h" | sed -E 's/.*PHYSICAL_TESTS\+?=\(//; s/\).*$//'; } | grep -oE '"[^"$]+"' | tr -d '"'
    # $name: its assignments.
    sed -nE 's/^ *name="([^"$]+)" *$/\1/p' "$h"
}
check_hwtest_record_names() {
    local mark=$FAILS L="$ROOT/tools/hwtest-tests.txt" H="$ROOT/tools/hwtest.sh" caps names dup bad n
    [ -f "$L" ] || { fail "tools/hwtest-tests.txt is missing"; return; }
    # The list: each line a name and one capability its header defines, no name twice.
    caps=$(sed -nE 's/^#   ([a-z][a-z-]*)  +[^ ].*/\1/p' "$L")
    names=$(grep -vE '^(#|$)' "$L" | sed -E 's/ [^ ]+$//')
    bad=$(grep -vE '^(#|$)' "$L" | awk '{ print $NF }' | grep -vxF -f <(printf '%s\n' "$caps") || true)
    [ -z "$bad" ] || fail "tools/hwtest-tests.txt gives a capability its header doesn't define: $(printf '%s\n' "$bad" | sort -u | tr '\n' ' ')"
    dup=$(printf '%s\n' "$names" | sort | uniq -d)
    [ -z "$dup" ] || fail "tools/hwtest-tests.txt lists a name twice: $(printf '%s\n' "$dup" | head -1)"
    # hwtest's names, each in the list.
    bad=$(hwtest_record_names "$H" | sort -u | grep -vxF -f <(printf '%s\n' "$names") || true)
    [ -z "$bad" ] || fail "hwtest records a name tools/hwtest-tests.txt doesn't list: $(printf '%s\n' "$bad" | tr '\n' '|' | sed 's/|$//')"
    n=$(hwtest_record_names "$H" | sort -u | wc -l | tr -d ' ')
    # A stand-in: a literal, a looped and an assigned name that aren't listed must each be found.
    printf '%s\n' 'record PASS "status"' 'record FAIL "a stand-in name"' 'for t in "status" "a looped stand-in"; do' \
        '    record SKIP "$t" "x"' 'done' '    name="an assigned stand-in"' 'record PASS "$name"' 'record PASS "$other"' > "$WORK/hwtest-standin.sh"
    bad=$(hwtest_record_names "$WORK/hwtest-standin.sh" | sort -u | grep -vxF -f <(printf '%s\n' "$names") | tr '\n' '|')
    [ "$bad" = '?$other|a looped stand-in|a stand-in name|an assigned stand-in|' ] ||
        fail "check 11's record-name rule misses an unlisted name in a stand-in hwtest: found '$bad'"
    if [ "$FAILS" = "$mark" ]; then pass "hwtest's $n record names are all in tools/hwtest-tests.txt ($(printf '%s\n' "$names" | wc -l | tr -d ' ') shared names, each with a defined capability); a stand-in's unlisted names are found"; fi
}
check_hwtest_record_names
# Each recorder, run with stand-ins for what it writes to: `true && <it> PASS ... || <it> FAIL ...` must record
# one result, and `false && ...` one FAIL. hwtest's with no progress label open and with one.
check_recorders() {
    local mark=$FAILS out want tmp
    tmp=$(mktemp -d)
    out=$(RESULTS=(); T_MARK=0; RUN_LABEL=; RUN_END=; tm() { :; }
          eval "$(sed -n '/^record() {/,/^}/p' "$ROOT/tools/hwtest.sh")"
          { true && record PASS a || record FAIL a
            RUN_LABEL=label; true && record PASS b || record FAIL b
            false && record PASS c || record FAIL c; } >/dev/null
          printf '%s\n' "${RESULTS[@]}")
    want=$'PASS|a|\nPASS|b|\nFAIL|c|'
    [ "$out" = "$want" ] || fail "hwtest's record() doesn't return 0, so 'cond && record PASS || record FAIL' records twice: $(printf '%s' "$out" | tr '\n' ' ')"
    out=$(RES=$tmp/results.txt; OUT=$tmp; T_MARK=$(date +%s); PROMPTED=0; AT_BOX_T0=; AT_BOX_T1=
          eval "$(sed -n '/^record() {/,/^}/p' "$ROOT/tools/kit/sl4kit.sh")"
          { true && record DONE k.a - x || record FAIL k.a - x; } >/dev/null
          cut -f1,2 "$tmp/results.txt" | tr '\t' '|')
    [ "$out" = "DONE|k.a" ] || fail "the kit's record() doesn't return 0: $(printf '%s' "$out" | tr '\n' ' ')"
    out=$(RESULTS=(); US=$'\x1f'
          eval "$(sed -n '/^result() {/,/^}/p; /^wrap() {/,/^}/p' "$ROOT/tools/validate.sh")"
          { true && result PASS v || result FAIL v; } >/dev/null
          printf '%s\n' "${RESULTS[@]}" | tr "$US" '|')
    [ "$out" = "PASS|v|" ] || fail "validate's result() doesn't return 0: $(printf '%s' "$out" | tr '\n' ' ')"
    # validate's summary, from hwtest-results.txt's lines: a detail with a "|" in it, failed and skipped; and a step's
    # detail longer than a line, wrapped onto an indented line, not cut.
    printf '%s\n' "FAIL|check while unplugged|./flash --check | grep 'not found': exit 1|debug build, 48000 Hz" \
        "SKIP|a skipped test|a | b|debug build, 48000 Hz" > "$tmp/hwtest-results.txt"
    out=$(RUN=$tmp; US=$'\x1f'; fail=1; SERATO=Serato; SERATO_STEP=1
          RESULTS=("PASS${US}tools built${US}" "FAIL${US}a long step${US}$(printf 'word%02d ' $(seq 1 24))/Applications/_A Long Name.app")
          eval "$(sed -n '/^wrap() {/,/^}/p' "$ROOT/tools/validate.sh")"
          eval "$(sed -n '/^H="\$RUN\/hwtest-results.txt"$/,/^\[ -n "\$nt" \]/p' "$ROOT/tools/validate.sh")")
    want=$'Failed:\n  a long step: word01 word02 word03 word04 word05 word06 word07 word08 word09 word10 word11 word12 word13 word14 word15\n      word16 word17 word18 word19 word20 word21 word22 word23 word24 /Applications/_A Long Name.app\n  hwtest (debug build, 48000 Hz), check while unplugged: ./flash --check | grep \'not found\': exit 1\nNot tested:\n  a skipped test: a | b'
    [ "$out" = "$want" ] || fail "validate's summary doesn't print a hwtest detail with a '|' whole, or a long detail wrapped whole: $(printf '%s' "$out" | tr '\n' '/')"
    rm -rf "$tmp"
    if [ "$FAILS" = "$mark" ]; then pass "hwtest's record(), the kit's record() and validate's result() return 0: 'cond && record PASS || record FAIL' records one result, a label open or not; validate's summary prints a hwtest detail with a '|' whole, and a long detail wrapped, not cut"; fi
}
check_recorders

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

# 13. The launchers get past their screen clear with no screen to clear.
# launcher_prefix <launcher> <out>: the launcher's lines up to its one screen clear, then a marker, written to out,
# safe to run by itself whatever the launcher holds. The cut ends at the clear's own line number (head -n), whatever
# follows "clear" on it, so a bare clear can't stretch it to the end of the file. It refuses, saying why on stdout
# (status 1), if there isn't exactly one clear line, or if the cut runs anything that installs, removes or restarts
# (sudo, installer, pkgutil, rm, launchctl, killall), comments aside.
launcher_prefix() {
    local f=$1 out=$2 lines n bad
    lines=$(grep -nE '^[[:space:]]*clear([[:space:]]|$)' "$f" | cut -d: -f1)
    [ "$(printf '%s\n' "$lines" | grep -c .)" = 1 ] || { echo "it has $(printf '%s\n' "$lines" | grep -c .) screen clear lines, not one"; return 1; }
    n=$lines
    head -n "$n" "$f" > "$out"
    bad=$(grep -v '^[[:space:]]*#' "$out" | sed 's/[[:space:]]#.*//' | grep -nwE 'sudo|installer|pkgutil|rm|launchctl|killall' || true)
    [ -z "$bad" ] || { echo "its lines up to the clear would run: $(printf '%s' "$bad" | head -n 2 | tr '\n' ' ')"; return 1; }
    echo 'echo "PAST-CLEAR"' >> "$out"
}
check_launchers_clear() {
    local f name n=0 prefix why last
    LAUNCHERS_CHECKED=0
    prefix="$WORK/launcher-prefix.sh"
    for f in "$TOP"/*.command "$TOP/$ES"/*.command; do
        [ -f "$f" ] || continue
        n=$((n + 1)); name=${f#"$TOP"/}
        # Every bash it runs is macOS's own, /bin/bash, the one the checks here parse and run with.
        grep -v '^[[:space:]]*#' "$f" | grep -qE '(^|[^/[:alnum:]_.-])bash([[:space:]]|$)' && fail "$name runs bash from PATH, not /bin/bash"
        # Its closing "Press Return" read: at the end of input (stdin closed, or run from a script) it still exits 0.
        last=$(grep -v '^[[:space:]]*$' "$f" | tail -n 1)
        case $last in (read\ *) case $last in (*'|| true') ;; (*) fail "$name: its closing read isn't followed by || true, so it exits 1 at the end of input" ;; esac ;; esac
        grep -qE '^[[:space:]]*clear([[:space:]]|$)' "$f" || continue   # no screen clear (the SL 2's and SL 3's firmware launchers): nothing to stop on
        LAUNCHERS_CHECKED=$((LAUNCHERS_CHECKED + 1))
        if [ "$(grep -cE '^[[:space:]]*clear([[:space:]]|$)' "$f")" != 1 ] || ! grep -qE '^[[:space:]]*clear 2>/dev/null \|\| true([[:space:]]|$)' "$f"; then
            fail "$name: its screen clear isn't the one line \`clear 2>/dev/null || true\`"
            continue
        fi
        # Its lines up to the clear, then a marker: nothing after the clear runs, and nothing is run if the cut would
        # do anything.
        why=$(launcher_prefix "$f" "$prefix") || { fail "$name: not run: $why"; continue; }
        [ "$(TERM=dumb /bin/bash "$prefix" 2>/dev/null </dev/null | tail -n 1)" = PAST-CLEAR ] || fail "$name stops at its screen clear with TERM=dumb"
        [ "$(env -u TERM /bin/bash "$prefix" 2>/dev/null </dev/null | tail -n 1)" = PAST-CLEAR ] || fail "$name stops at its screen clear with no TERM"
    done
    [ "$n" -gt 0 ] || fail "no .command in the zip's $TOPNAME folder"
}
# The cut on stand-ins, never run: a bare clear ends it at the clear (what follows isn't in it), two clears and a
# sudo before the clear are refused.
check_launcher_prefix_cut() {
    local d="$WORK/prefix-test" why
    mkdir -p "$d"
    printf '#!/bin/bash\nset -e\nclear\necho "RAN-PAST-CLEAR"\n' > "$d/bare.command"
    printf '#!/bin/bash\nclear\necho x\nclear 2>/dev/null || true\n' > "$d/two.command"
    printf '#!/bin/bash\n# sudo in a comment is fine\nsudo -n true\nclear 2>/dev/null || true\n' > "$d/sudo.command"
    if launcher_prefix "$d/bare.command" "$d/out" >/dev/null && ! grep -q RAN-PAST-CLEAR "$d/out" && [ "$(grep -c . "$d/out")" = 4 ]; then :; else
        fail "check 13's cut: a bare clear doesn't end it at the clear"; fi
    why=$(launcher_prefix "$d/two.command" "$d/out") && fail "check 13's cut: two screen clears aren't refused"
    why=$(launcher_prefix "$d/sudo.command" "$d/out") && fail "check 13's cut: a sudo before the clear isn't refused"
    case $why in *sudo*) ;; *) fail "check 13's cut: the refusal of a sudo before the clear doesn't name it ($why)" ;; esac
}
mark=$FAILS
check_launcher_prefix_cut
check_launchers_clear
[ "$FAILS" = "$mark" ] && pass "the $LAUNCHERS_CHECKED launchers with a screen clear get past it with TERM=dumb and with no TERM (the cut ends at the clear, and refuses anything that would act); every closing read exits 0 at the end of input, and every bash they run is /bin/bash"

# 14. The zip's layout, exactly, and the Español/ commands: each only sets the language and runs its English twin.
check_layout() {
    local mark=$FAILS want got es en d out
    want=$( {
        printf '%s\n' Install.command Uninstall.command Control-Panel.command Test-Kit.command \
            Diagnostic-Capture.command README.txt RaneSL4-macOS-Universal.pkg "$ES/LEEME.txt" "$ES/Instalar.command" \
            "$ES/Desinstalar.command" "$ES/Panel-de-Control.command" "$ES/Pruebas.command" \
            tools/kit/sl4diag.sh tools/kit/sl4kit.sh
        (cd "$ROOT" && git ls-files tools/firmware)
    } | sed "s#^#$TOPNAME/#" | LC_ALL=C sort)
    got=$(zipinfo -1 "$ZIP" 2>/dev/null | grep -v '/$' | LC_ALL=C sort)
    [ "$got" = "$want" ] || fail "the zip's files aren't the layout (- expected, + in the zip): $(diff <(printf '%s\n' "$want") <(printf '%s\n' "$got") | grep '^[<>]' | sed 's/^</-/; s/^>/+/' | head -n 8 | tr '\n' ' ')"
    # Each wrapper: three lines, executable; run from a folder with a space in its path, beside a stand-in twin.
    d="$WORK/wrap test/$TOPNAME"
    mkdir -p "$d/$ES"
    for es in Instalar:Install Desinstalar:Uninstall Panel-de-Control:Control-Panel Pruebas:Test-Kit; do
        en=${es#*:}; es=${es%%:*}
        f="$TOP/$ES/$es.command"
        [ -f "$f" ] || continue
        [ -x "$f" ] || fail "$ES/$es.command isn't executable"
        [ "$(sed -n 1p "$f")" = '#!/bin/bash' ] && [ "$(wc -l < "$f" | tr -d ' ')" = 3 ] && sed -n 2p "$f" | grep -q '^# ' \
            && [ "$(sed -n 3p "$f")" = "UI_LANG=es exec /bin/bash \"\$(cd \"\$(dirname \"\$0\")/..\" && pwd)/$en.command\"" ] \
            || fail "$ES/$es.command isn't its shebang, one comment and UI_LANG=es exec /bin/bash on ../$en.command"
        cp "$f" "$d/$ES/"
        printf '#!/bin/bash\necho "ran $0 UI_LANG=$UI_LANG"\n' > "$d/$en.command"
        out=$(cd / && env -u UI_LANG /bin/bash "$d/$ES/$es.command" 2>&1 </dev/null || true)
        [ "$out" = "ran $d/$en.command UI_LANG=es" ] || fail "$ES/$es.command, run, gives '$out', not 'ran $d/$en.command UI_LANG=es'"
    done
    if [ "$FAILS" = "$mark" ]; then pass "the zip is the layout ($(printf '%s\n' "$want" | wc -l | tr -d ' ') files in $TOPNAME, $ES in NFC), and each $ES command only runs its English twin with UI_LANG=es"; fi
}
if [ -f "$ZIP" ]; then check_layout; fi

# 15. The shared phrases: no tracked file holds a retired phrase (docs/PHRASES.md, its "retired:" list).
# PHRASES_WRAPPED: an awk program printing file:line for each retired phrase (the file PF, one a line) that
# starts on a line and ends on the next. The next line's indent and comment marker (#, //, *, <!--, >) are
# dropped and the two joined with a space, case ignored; a phrase whole on either line is left to grep.
PHRASES_WRAPPED='BEGIN { while ((getline l < PF) > 0) p[++n] = tolower(l) }
    FNR == 1 { prev = "" }
    { cur = tolower($0); sub(/^[ \t]*(#+|\/\/+|\*|<!--|>)?[ \t]*/, "", cur)
      if (prev != "" && cur != "") { j = prev " " cur
          for (i = 1; i <= n; i++) if (index(j, p[i]) && !index(prev, p[i]) && !index(cur, p[i])) print FILENAME ":" (FNR - 1) }
      prev = tolower($0); sub(/[ \t]+$/, "", prev) }'
check_phrases() {
    local list phrase hits args=() tmp out want
    if ! (cd "$ROOT" && git ls-files --error-unmatch docs/PHRASES.md >/dev/null 2>&1); then
        fail "docs/PHRASES.md isn't a file git tracks in $ROOT"; return
    fi
    # The retired list: each `- "<text>"` line after the "retired:" comment.
    list=$(sed -n '/^<!-- retired:/,$ s/^- "\(.*\)"$/\1/p' "$ROOT/docs/PHRASES.md")
    if [ -z "$list" ]; then fail "docs/PHRASES.md has no retired list (- \"<text>\" lines after its retired: comment)"; return; fi
    while IFS= read -r phrase; do args+=(-e "$phrase"); done <<< "$list"
    tmp=$(mktemp -d)
    printf '%s\n' "$list" > "$tmp/retired.txt"
    # The wrapped-phrase search, tried first on a stand-in: a phrase wrapped in a comment, in an indented
    # text, whole on a line (grep's), and two lines with none.
    printf '%s\n' 'x' '# It was a stand-in' '# PHRASE for the test, then' '    Never a stand-in phrase for the test.' 'a b' \
        '  a stand-in' '  phrase for the test' 'c' > "$tmp/stand-in.txt"
    out=$(cd "$tmp" && printf 'a stand-in phrase for the test\n' > one.txt && LC_ALL=en_US.UTF-8 awk -v PF=one.txt "$PHRASES_WRAPPED" stand-in.txt)
    want=$'stand-in.txt:2\nstand-in.txt:6'
    [ "$out" = "$want" ] || fail "check 15's wrapped-phrase search, on a stand-in, gave $(printf '%s' "$out" | tr '\n' ' '), not $(printf '%s' "$want" | tr '\n' ' ')"
    # Every tracked text file but those that quote history (UPSTREAM.md at the top or in docs/, wherever a
    # driver keeps it), searched for all of them at once.
    hits=$(cd "$ROOT" && git ls-files -z -- . ':(exclude)docs/PHRASES.md' ':(exclude)CHANGELOG.md' ':(exclude)UPSTREAM.md' \
        ':(exclude)docs/UPSTREAM.md' \
        | xargs -0 grep -HIinF "${args[@]}" -- 2>/dev/null | cut -d: -f1,2 || true)
    # The same files, text only, for a phrase wrapped onto the next line.
    hits=$(printf '%s\n' "$hits"
           cd "$ROOT" && git ls-files -z -- . ':(exclude)docs/PHRASES.md' ':(exclude)CHANGELOG.md' ':(exclude)UPSTREAM.md' \
               ':(exclude)docs/UPSTREAM.md' | xargs -0 grep -Il --null '' -- \
               | LC_ALL=en_US.UTF-8 xargs -0 awk -v PF="$tmp/retired.txt" "$PHRASES_WRAPPED" || true)
    hits=$(printf '%s\n' "$hits" | grep -v '^$' | sort -t: -k1,1 -k2,2n -u || true)
    rm -rf "$tmp"
    if [ -n "$hits" ]; then
        fail "a retired phrase (docs/PHRASES.md) at $(printf '%s\n' "$hits" | wc -l | tr -d ' ') places: $(printf '%s\n' "$hits" | tr '\n' ' ')"
    else
        pass "no tracked file holds a retired phrase ($(printf '%s\n' "$list" | wc -l | tr -d ' ') in docs/PHRASES.md)"
    fi
}
check_phrases

# 16. The shared files: tools/shared.txt's md5s, and the names each device block sets.
# shared_md5 <whole|body|ui-lang> <file>: the md5 the manifest gives for that kind of line, or why there's none.
shared_md5() {
    local a b
    case $1 in
        whole) md5 -q "$2" ;;
        body)
            # Outside the device block: the file with the lines from its first `# =====` rule to its second removed.
            a=$(grep -n '^# =====' "$2" | sed -n 1p | cut -d: -f1 || true)
            b=$(grep -n '^# =====' "$2" | sed -n 2p | cut -d: -f1 || true)
            [ -n "$b" ] || { echo "no device block (two \`# =====\` rules)"; return 1; }
            sed "${a},${b}d" "$2" | md5 -q ;;
        ui-lang)
            grep -q '^# >>> ui-lang' "$2" || { echo "no ui-lang snippet"; return 1; }
            sed -n '/^# >>> ui-lang/,/^# <<< ui-lang/p' "$2" | md5 -q ;;
        *) echo "an unknown kind, $1"; return 1 ;;
    esac
}
# for_us <drivers>: whether a line's driver list (all, or slugs with commas) includes this driver.
for_us() { case ",$1," in ,all, | *",$SLUG,"*) return 0 ;; *) return 1 ;; esac; }
check_shared() {
    local m=$ROOT/tools/shared.txt mark=$FAILS nf=0 nk=0 path kind sum who names f got key blk
    [ -f "$m" ] || { fail "no tools/shared.txt"; return; }
    # Each file line: <path> <kind> <md5> <drivers>, BOX in a path standing for the driver's slug.
    while read -r path kind sum who; do
        case $path in '' | '#'* | keys) continue ;; esac
        for_us "$who" || continue
        f=$ROOT/${path//BOX/$SLUG}
        if [ ! -f "$f" ]; then fail "tools/shared.txt lists ${path//BOX/$SLUG}, which isn't here"; continue; fi
        nf=$((nf + 1))
        if ! got=$(shared_md5 "$kind" "$f"); then fail "tools/shared.txt: ${path//BOX/$SLUG}: $got"; continue; fi
        [ "$got" = "$sum" ] || fail "tools/shared.txt: ${path//BOX/$SLUG} ($kind) is $got, not $sum: copy it from the reference driver, or change its line in all four"
    done < "$m"
    # Each keys line: keys <path> <drivers> <name>...: the names its device block sets, as NAME= (at a line's
    # start or after a `;`) or as a function, name() {.
    while read -r key path who names; do
        [ "$key" = keys ] || continue
        for_us "$who" || continue
        f=$ROOT/${path//BOX/$SLUG}
        [ -f "$f" ] || { fail "tools/shared.txt's keys: ${path//BOX/$SLUG} isn't here"; continue; }
        blk=$(awk '/^# =====/ { n++; next } n == 1' "$f")
        for key in $names; do
            nk=$((nk + 1))
            case $key in
                *'()') grep -qE "^${key%()}\(\) *\{" <<< "$blk" ;;
                *) grep -qE "(^|;[[:space:]]*)$key=" <<< "$blk" ;;
            esac || fail "${path//BOX/$SLUG}'s device block doesn't set $key (tools/shared.txt's keys)"
        done
    done < "$m"
    if [ "$FAILS" = "$mark" ]; then pass "the shared files: $nf as tools/shared.txt gives them, and $nk device-block keys set"; fi
}
check_shared

# 17. No tracked file cites a source or doc file by line number.
# LINE_CITE_RE: a file name with a source or doc extension (or Makefile) then :N or #LN; the name then ", line N";
# "line(s) N of/in" then the name; or "(:N)". Case ignored.
LINE_CITE_EXT='(m|mm|h|c|cc|cpp|swift|s|sh|command|py|md|txt|strings|plist|html|json|ya?ml|mk)'
LINE_CITE_NAME="([A-Za-z0-9_][A-Za-z0-9_./-]*\.$LINE_CITE_EXT|Makefile)"
LINE_CITE_RE="$LINE_CITE_NAME(:[0-9]+|#L[0-9]+)|$LINE_CITE_NAME[\`\"')]*,? lines? [0-9]|lines? [0-9]+((-|–)[0-9]+)? (of|in) [\`\"]*$LINE_CITE_NAME|\(:[0-9]+\)"
# LINE_CITE_ALLOW: <path> <text>, one a line: a line of that file holding that text is test data, not a citation.
LINE_CITE_ALLOW='tools/check-package.sh (stand-in)
tools/check-package.sh stand-in.txt:'
# line_cites <file>...: each line citing a file by line number, as path:line:text.
line_cites() { LC_ALL=en_US.UTF-8 grep -HInEi "$LINE_CITE_RE" "$@" 2>/dev/null || true; }
check_line_cites() {
    local tmp got want raw hits mark=$FAILS
    # The stand-in: each F line must be found, and no N line.
    tmp=$(mktemp -d)
    cat > "$tmp/stand-in.txt" <<'EOF'
F see plugin/SL4Device.m:687 (stand-in)
F (`docs/SL4-AUDIO-ENGINE.md:1055-1056`) (stand-in)
F https://github.com/o/r/blob/main/tools/hwtest.sh#L45 (stand-in)
F in `tools/sl4panel.m`, line 121 (stand-in)
F lines 4–6 of `docs/SL4-COMMANDS.md` (stand-in)
F Makefile:2 and `usb_open_hid()` (:1951) (stand-in)
N `plugin/SL4Device.m`, `usb_open_hid()`, "g_bootstrap_open" (stand-in)
N `docs/SL4-AUDIO-ENGINE.md`, entry 82; frames 5–14 (stand-in)
N firmware 1.10 `0x2EE`; `04b4:8613`; 10:00:05.000; port 8080:80 (stand-in)
N lines 2, 3 and 9 must be found; a line 10 of its kit; the line count 3 of 4 (stand-in)
EOF
    got=$(line_cites "$tmp/stand-in.txt" | cut -d: -f2 | tr '\n' ' ')
    want=$(grep -n '^F ' "$tmp/stand-in.txt" | cut -d: -f1 | tr '\n' ' ')
    rm -rf "$tmp"
    [ "$got" = "$want" ] || fail "check 17's line-number search finds lines '$got' of its stand-in, not '$want'"
    # Every tracked text file, but those that quote history (grep finding none is no error).
    raw=$(cd "$ROOT" && git ls-files -z -- . ':(exclude)UPSTREAM.md' ':(exclude)docs/UPSTREAM.md' | xargs -0 grep -Il --null '' -- |
        xargs -0 grep -HInEi "$LINE_CITE_RE" -- 2>/dev/null || true)
    # Less the allowed test data. The list goes through the environment: awk -v refuses a value with a newline.
    if ! hits=$(printf '%s\n' "$raw" | LINE_CITE_ALLOW="$LINE_CITE_ALLOW" awk 'BEGIN { n = split(ENVIRON["LINE_CITE_ALLOW"], a, "\n")
                for (i = 1; i <= n; i++) { p[i] = substr(a[i], 1, index(a[i], " ") - 1); t[i] = substr(a[i], index(a[i], " ") + 1) } }
            $0 == "" { next } { f = $0; sub(/:.*/, "", f); for (i = 1; i <= n; i++) if (f == p[i] && index($0, t[i])) next; print }' |
            cut -d: -f1,2); then
        fail "check 17's allowlist filter failed"; return
    fi
    # The search must have found the stand-in's own lines here, for the allowlist to take out: a search that
    # finds nothing would pass every file.
    printf '%s\n' "$raw" | grep -qF '(stand-in)' || fail "check 17's search didn't find its own stand-in lines in tools/check-package.sh"
    [ -z "$hits" ] || fail "a file cited by line number at $(printf '%s\n' "$hits" | wc -l | tr -d ' ') places (cite a heading, entry, function, key or quoted string instead): $(printf '%s\n' "$hits" | tr '\n' ' ')"
    if [ "$FAILS" = "$mark" ]; then pass "no tracked file cites a file by line number; a stand-in's $(printf '%s' "$want" | wc -w | tr -d ' ') are found"; fi
}
check_line_cites

if [ "$FAILS" = 0 ]; then echo "check-package: PASS"; else echo "check-package: FAIL ($FAILS)"; exit 1; fi
