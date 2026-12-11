# Localisation

How the installer, the end-user commands and their instructions choose English or Spanish, the same way in
the SL 2, SL 3, SL 4 and Sixty-series drivers. This document is the same in all four repositories. `<X>`
stands for the driver's name: `SL2`, `SL3`, `SL4` or `Sixty`.

**Two rules:**
- **The installer package follows the Mac's language** (Ben, 2026-12-03): the first of the user's preferred
  languages (System Settings → General → Language & Region) that is Spanish (`es`, `es-ES`, `es-419`, …) or
  English (`en`, `en-GB`, …) wins; English if neither is in the list (section 1).
- **The commands speak the language of the folder they're in** (Ben, 2026-12-04, the download layout): the
  English commands at the top of the download always speak English; each command in its `Español/` folder
  runs its English twin in Spanish. The Mac's language plays no part, so a user picks the language by the
  command they open, and a command run with `sudo` or over ssh speaks the same as a double-clicked one
  (sections 2 and 3).

## 1. The package's pages and title

- `Installer/package/resources/en.lproj` and `es.lproj` hold the same files: `Welcome.html`,
  `Conclusion.html` and `Localizable.strings`. A ReadMe page, if one is added, goes in both.
- `Distribution.xml`'s `<title>` is the key `DISTRIBUTION_TITLE`; each `Localizable.strings` gives its
  value. Rane's own Sixty-Two package does the same [read: its `Distribution` and
  `Resources/en.lproj/Localizable.strings`].
- **How Installer picks:** the first of the user's preferred languages that the package has an `.lproj`
  for, passing over those it has none for; `en.lproj` if none matches. Checked with `installer -pkginfo`,
  which reads the package without installing it, with the installer tool's `AppleLanguages` set for each
  run (`defaults write installer AppleLanguages -array …`, read back to confirm, then deleted):
  `es`, `es-419`, `es-ES`, `de, es`, `fr, es`, `es, en` and `it-IT, es-ES` gave the Spanish title; `fr`,
  `pt-BR`, `de, fr`, `en, es` and `de, en-GB, es` the English one [measured: macOS 27, the Sixty-series
  package, 2026-12-03; the SL 2's package gave the same, measured by its maintainers]. CFBundle's own
  matching (`CFBundleCopyLocalizationsForPreferences`) gives the same answer in every case. Installer.app
  uses the same lookup [inferred]; its window wasn't opened.
  - When measuring, read the setting back and wait before running `installer`. Run straight after
    `defaults write`, it can still see the previous setting, which made an earlier measurement here
    report `de, es` as English.
- `Localizable.strings` is UTF-8 text, which Installer reads (check 7 parses it, as `plutil -lint` does).

## 2. The end-user scripts

- **The download** is one folder, `Rane-<X>-Installer` (`docs/RELEASING.md`; `tools/check-package.sh`, check 14,
  checks the layout exactly):
  ```
  Rane-<X>-Installer/
    README.txt                 the instructions, in English
    Install.command            Uninstall.command   Control-Panel.command
    (each driver's own, e.g. the Sixty-series' Test-Kit.command and Diagnostic-Capture.command)
    Rane<X>-macOS-Universal.pkg
    tools/                     what the commands run from the download, before installing
    Español/
      LEEME.txt                the instructions, in Spanish
      Instalar.command         Desinstalar.command   Panel-de-Control.command
      (the Spanish twin of each English command that has one, e.g. Pruebas.command)
  ```
- **Each `Español/` command is a wrapper of three lines,** its shebang, one comment, and
  `UI_LANG=es exec /bin/bash "$(cd "$(dirname "$0")/.." && pwd)/<Twin>.command"`: it sets the language and
  runs its English twin in the folder above, resolved from its own path, so it works from wherever the folder
  was unzipped, a path with spaces included. It holds nothing else, so the two can't drift.
- **A command with no Spanish twin is English only,** and says so: it sets `export UI_LANG=en`, and holds
  neither the snippet nor `msg` (the Sixty-series' `Diagnostic-Capture.command`, which the instructions in
  both languages name).
- **Every other English `.command` holds the ui-lang snippet**, the same in every copy, between its
  `# >>> ui-lang` and `# <<< ui-lang` lines, near the top, before the first message:
  ```bash
  [ "${UI_LANG:-}" = es ] || UI_LANG=en
  export UI_LANG
  msg() {
      if [ "$UI_LANG" = es ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi
  }
  ```
  `UI_LANG` is `es` only when it comes in as `es` (from a wrapper), and `en` otherwise; it is exported, so
  the tools the command runs (the diagnostic, the test kit) speak the same. It works under `bash` with
  `set -euo pipefail`. `msg EN ES` prints the message in that language.
- **Copied, not sourced:** a `.command` is double-clicked from wherever the user put it, and the
  control-panel one is often copied out of the folder alone. A sourced file that's missing would stop a
  `set -e` script before it says anything. `tools/check-package.sh` compares every copy with
  `Install.command`'s, so they can't drift.
- **Every message goes through `msg`, with the English first and the Spanish next to it:**
  ```bash
  msg "Press Return to close this window..." \
      "Pulsa Retorno para cerrar esta ventana..."
  read -p "$(msg "Press Return to quit..." "Pulsa Retorno para salir...")"
  ```
  `echo` prints only blank and ruled (`====`) lines. Text the same in both languages (a URL) is still
  given twice. A yes/no prompt accepts `y` and `s` in either language. A message that names another command
  names it in its own language: `Uninstall.command` in the English, `Desinstalar.command` in the Spanish.
- **No quotes inside a message's own text.** check-package's check 8 reads each `msg` call's two
  strings with a simple pattern, which can't follow a quoted command substitution inside them, such as
  `msg "Unzipped $(basename "$z")" "..."`. Put such a value in a variable first, and use the variable:
  ```bash
  name=$(basename "$z")
  msg "Unzipped $name" "Descomprimido $name"
  ```

## 3. The instructions

- The zip ships both: `README.txt` (English) at the top and `Español/LEEME.txt` (Spanish, the same content).
  Not one chosen at install time: they are read in the unzipped folder, before anything is installed.
- `README.txt` says in one line at the top that the Spanish instructions and commands are in `Español`.
  `LEEME.txt` opens, under its title, with "English: README.txt, in the folder above.", and lists its own
  folder's commands. Each names the other.
- Near the top of each, **"Which one do I run?"** (`¿Cuál ejecuto?`) says what each command is for, how long
  it takes and what to attach where; each command's own first lines say the same.
- The installer's English pages name `Uninstall.command` and the Spanish ones `Desinstalar.command`, in
  `Español`, and say where each is.
- A change to one file is made to the other in the same commit.

## 4. The diagnostic and the test kit

The diagnostic and the one-click test kit follow the same rules with the same code:
- their `.command` and shell scripts hold the snippet and print through `msg`, as in section 2;
- a compiled tool that prints to the user decides the same way: Spanish when the environment's `UI_LANG` is
  `es`, English otherwise (the Sixty-series' `sixtykit`; `make kittest` checks it);
- **results that come back to the maintainers stay English** whatever the user's language: the report's
  field names, values and log lines, so reports from every user can be read and parsed the same way. Only
  what the user is told and asked is localised;
- **a prompt's second line is never translated**: in the test kit and every `hwtest`, each prompt is two
  lines, the instruction first, `>>> <instruction>`, then `    (waits up to <n> s for the change; <id>)`, or
  in the test kit `    (waits for your answer; <id>)` for a typed answer (`docs/TEST-DESIGN.md`, goals 5 and 6;
  `CONTRIBUTING.md`, section 7). Only the instruction is in the user's language (a typed answer's keys end it); the
  wait and the id are not, so one pattern finds every prompt in either;
- their commands are named in the instructions of their language (check 9 fails otherwise);
- the GitHub issue forms that ask for their files (`.github/ISSUE_TEMPLATE`) are English only: maintainers
  read them, and what they collect is English already.

## 5. The control panel app

Not localised; it is English. Doing it would be small but not trivial [read: the Sixty Control Panel's
`SixtyControlPanel.swift`, 914 lines, ported from the SL 4's]:
- about 70 user-visible strings, in one Swift file;
- 16 are literals in `Text`, `Picker`, `Toggle` or `Button`, which SwiftUI looks up in the app's
  `Localizable.strings` with no code change (3 of them interpolate, so their keys take `%@`);
- 13 more are literal titles of the panel's own `LabeledRow`, which takes a `String`: typing its title
  `LocalizedStringKey` localises them all;
- the rest are built as `String` (status messages, channel and port names, notes, `String(format:)`
  values) and each needs `String(localized:)`;
- `build-app.sh` builds with `swiftc`, not Xcode, so a String Catalog (`.xcstrings`) isn't compiled: it
  would copy a hand-written `es.lproj/Localizable.strings` into `Contents/Resources`;
- a check that both `.lproj` folders give every key.

## 6. What `tools/check-package.sh` checks

- 7: `en.lproj` and `es.lproj` hold the same files; `Distribution`'s title is the key; each
  `Localizable.strings` gives it; `installer -pkginfo` shows a title, not the key.
- 8: the snippet, taken from `Install.command`, gives `en` with `UI_LANG` unset, empty, `en`, `es_ES` or `fr`,
  and `es` with `es`, under `set -euo pipefail`, and exports it; every other English `.command` in the zip
  holds the same snippet, but an English-only one, which sets `UI_LANG=en` and has no `msg`; outside it, no
  `echo` of text, no `printf`, `read -p` prompts from `msg`, and every `msg` has two non-empty strings. A shell
  script that writes an English report (the Sixty-series diagnostic) holds it too, and every `msg` in it has
  both strings; its report it writes with `printf`.
- 9: `README.txt` names every English command and `Español/LEEME.txt`, and points to `Español` in its first
  lines; `LEEME.txt` names every command beside it, each English-only command and `README.txt`.
- 14: the zip's layout, exactly, names byte for byte (`Español` in NFC); each `Español/` command is the
  three-line wrapper, executable, and run from a path with a space beside a stand-in twin, runs that twin
  with `UI_LANG=es`.
- 15: no file git tracks holds a phrase from `docs/PHRASES.md`'s retired list (its `- "<text>"` lines after the
  `retired:` comment), case ignored, but `docs/PHRASES.md`, `CHANGELOG.md` and `UPSTREAM.md` (or
  `docs/UPSTREAM.md`), which quote history. A phrase wrapped onto the next line is found too. Each hit is printed
  as file:line. The shared wording itself is `docs/PHRASES.md`.
- 16: each file `tools/shared.txt` lists for the driver has the md5 its line gives (of the whole file, of what's
  outside its device block, or of its ui-lang snippet), and each device block sets the names its `keys` line
  gives. `tools/shared.txt` is the same in all four, so a shared file changes in all four with its line.
- 17: no file git tracks cites a source or doc file by line number (`file.m:<n>`, `file.md:<n>-<m>`, `#L<n>`,
  "`file.m`, line <n>", "lines <n>-<m> of `file.md`", "(:<n>)"), but `UPSTREAM.md` (or `docs/UPSTREAM.md`),
  which quotes history; a reference names a heading, a bug catalogue entry, a function or key name, or a quoted
  string instead. Its allowlist holds only test data, and a stand-in's citations must be found and its near
  misses not.
