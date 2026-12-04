# Localisation

How the installer and the end-user instructions choose English or Spanish. The rule (Ben, 2026-12-03):
they follow the OS language, in English and Spanish, the same way in the SL 2, SL 3, SL 4 and Sixty-series
drivers. This document is the same in all four repositories. `<X>` stands for the driver's name in file
names: `SL2`, `SL3`, `SL4` or `Sixty`.

**The rule:** the first of the user's preferred languages (System Settings → General → Language & Region)
that is Spanish (`es`, `es-ES`, `es-419`, …) or English (`en`, `en-GB`, …) wins; English if neither is in
the list. Languages before it that the installer has no pages in are passed over, as Installer.app passes
them over (section 1): `de, es` gives Spanish, `de, en-GB, es` English. English is the fallback, never the
file name or the folder.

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

- Every `.command` in `Installer/` holds `tools/ui-lang.sh` **verbatim**, between its `# >>> ui-lang` and
  `# <<< ui-lang` lines, near the top, before the first message. It sets `UI_LANG` to `es` or `en`
  by the rule above, walking `defaults read -g AppleLanguages` in order, so the scripts always speak the
  language the installer's pages are in. It defines `msg EN ES`, which prints the message in that
  language. It works under `bash` with `set -euo pipefail`, and falls back to English if
  `defaults` fails.
- **Run as the user, not as root:** `defaults read -g` reads the preferences of whoever runs it. A
  double-clicked `.command` runs as the user and calls `sudo` only for the commands that need it, so it
  speaks the user's language. A whole script run with `sudo` (for example `sudo bash
  Desinstalar-Rane-<X>.command`) reads root's preferences and speaks English. Keep `sudo` inside the
  scripts, on the commands that need it.
- **Copied, not sourced:** a `.command` is double-clicked from wherever the user put it, and the
  control-panel one is often copied out of the folder alone. A sourced file that's missing would stop a
  `set -e` script before it says anything. `tools/check-package.sh` compares each copy with
  `tools/ui-lang.sh`, so they can't drift.
- **Every message goes through `msg`, with the English first and the Spanish next to it:**
  ```bash
  msg "Press ENTER to close this window..." \
      "Pulsa ENTER para cerrar esta ventana..."
  read -p "$(msg "Press ENTER to quit..." "Pulsa ENTER para salir...")"
  ```
  `echo` prints only blank and ruled (`====`) lines. Text the same in both languages (a URL) is still
  given twice. A yes/no prompt accepts `y` and `s` in either language.
- **No quotes inside a message's own text.** check-package's check 8 reads each `msg` call's two
  strings with a simple pattern, which can't follow a quoted command substitution inside them, such as
  `msg "Unzipped $(basename "$z")" "..."`. Put such a value in a variable first, and use the variable:
  ```bash
  name=$(basename "$z")
  msg "Unzipped $name" "Descomprimido $name"
  ```
- **The file names stay Spanish** (`Instalar-Rane-<X>.command`, `Desinstalar-Rane-<X>.command`,
  `Panel-Control-<X>.command`, the SL 2's and SL 3's `Firmware-<X>.command`, and the Sixty-series
  driver's diagnostic and test kit, `Diagnostico-Rane-Sixty.command` and `Pruebas-Rane-Sixty.command`):
  the SL READMEs' install steps, the release notes, the docs and the tools name them. English users find them through
  `README-INSTRUCTIONS.txt` (section 3), and English messages that name a command gloss it:
  "`Desinstalar-Rane-<X>.command` (uninstall)".

## 3. The instructions

- The zip ships both: `Installer/LEEME-INSTRUCCIONES.txt` (Spanish) and `Installer/README-INSTRUCTIONS.txt`
  (English, the same content). Not one chosen at install time: they are read in the unzipped folder,
  before anything is installed.
- `README-INSTRUCTIONS.txt` opens with each Spanish file name and its meaning in English (Install,
  Uninstall, Control panel, Firmware). `LEEME-INSTRUCCIONES.txt` opens, under its title, with
  "English: see README-INSTRUCTIONS.txt, in this folder." Each lists the other in its contents.
- The English pages call `Desinstalar-Rane-<X>.command` the uninstaller and say where it is.
- A change to one file is made to the other in the same commit.

## 4. The diagnostic and the test kit

The diagnostic and the one-click test kit follow the same rule with the same code:
- their `.command` and shell scripts hold `tools/ui-lang.sh` verbatim and print through `msg`, as in
  section 2;
- a compiled tool that prints to the user decides the same way, walking `[NSLocale preferredLanguages]`
  in order: the first that is `es` or starts `es-`, or is `en` or starts `en-`, wins; English if none is;
- **results that come back to the maintainers stay English** whatever the user's language: the report's
  field names, values and log lines, so reports from every user can be read and parsed the same way. Only
  what the user is told and asked is localised;
- **a prompt's second line is never translated**: in the test kit and every `hwtest`, each prompt is two
  lines, the instruction first, `>>> <instruction>`, then `    (waits up to <n> s for the change; <id>)`, or
  in the test kit `    (waits for your answer; <id>)` for a typed answer (`docs/TEST-DESIGN.md`, goals 5 and 6;
  `AGENTS.md`, "Testing"). Only the instruction is in the user's language (a typed answer's keys end it); the
  wait and the id are not, so one pattern finds every prompt in either;
- their commands are listed in both instruction files (check 9 fails otherwise), each with its meaning in
  English in `README-INSTRUCTIONS.txt` if its name is Spanish;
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
- 8: `tools/ui-lang.sh`, run with a stub for `defaults`, gives `es` for `es-ES, en-GB`, `es`, `es-419`,
  `de, es`, `fr, es-ES` and `es, en`, and `en` for `en-GB, es-ES`, `fr`, `de, fr`, `de, en-GB, es` and a
  failing `defaults`; every `.command` in the zip holds it verbatim; outside it, no `echo` of text, no
  `printf`, `read -p` prompts from `msg`, and every `msg` has two non-empty strings. A shell script that
  writes an English report (the Sixty-series diagnostic) holds it verbatim too, and every `msg` in it has
  both strings; its report it writes with `printf`.
- 9: the zip holds both instruction files, each naming the other and every command.
