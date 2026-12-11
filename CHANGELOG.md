# Changelog

All notable changes to the Rane SL4 macOS ARM Driver project are documented in this file.

## [Unreleased]

### Changed
- `make validate`'s steps are lettered phases (`--- Phase M.`), each line with the time it started, and hwtest's are numbered steps on indented dividers (`  == Step N.`), so neither is taken for the other, as in the SL 2's. hwtest's header names the step with the steps at the box, and `check-package.sh` check 11 checks its dividers.
- `make hwtest ARGS="--loopback"` checks the loopback's gain first (a tone through the cable, on the driver's meters: no cable, or the looped deck's PHONO / CD switch on PHONO, fails it), and `tools/hwtest.sh --check-setup` checks only the setup, which `make validate` runs before it installs anything, as in the SL 2's. The setup check moves from validate to hwtest, which no longer says the switch isn't checked.
- With the loopback on AUX, which has no PHONO / CD switch, a loop louder than the expected range is accepted and says so ("the setup is accepted: gain 8.0 dB through the loopback, above the expected -3 to 3 dB, with no switch to change"), where it said "the setup is right", as in the SL 2's.
- Every test run records how long it took, for the times the texts give (`docs/PHRASES.md`, section 2): `make validate` writes `timings.txt` in its run folder (each phase, the steps at the box, the Serato step, the whole run) and ends its summary with them against its device block, with the lines to paste where a time is not yet timed or off by more than a quarter (the steps at the box timed from the first change made there, not from the first prompt, and the whole run without the wait for someone to reach the box, which is shown apart); hwtest writes `hwtest-timings.txt` (each step, test and progress label, and the steps at the box), and its summary lists any test whose label says "(not yet timed)" with the seconds it took; the test kit's results hold `steps.txt` (each step's key, section, status and seconds, the Sixty-series kit's field names) and `timings.txt` (the whole run, the time at the box from the tester's first change to the last step, the first prompt's time and the wait between them, with the Sixty-series kit's names), and its summary a Time line; the diagnostic's report ends with its run time. `tools/timings.sh` reads a run folder, the Sixty-series kit's `results.json`, a tester's results or hwtest's timings and gives each time as the texts would, with its source, and what to change where a text's time is missing or off by more than a quarter.
- `make package` (check-package, check 5) fails on a script with a single quote in the word of a `${NAME:-word}` expansion (any of `-`, `=`, `?` and `+`, with or without the colon) outside a double-quoted part of it and outside a `$(...)` in it: macOS's bash 3.2 reads it as an opening quote, and the script can still parse, as something else.
- `make package` (check-package, check 17) fails on a tracked text file that cites a source or doc file by line number (`file.m:<n>`, `#L<n>`, "line <n>" with a file name, "(:<n>)"), which goes stale; `docs/OPEN-QUESTIONS.md` cites each place by a heading, catalogue entry, function, name or quoted phrase.
- `tools/latency/dptest.sh` and `restartcheck.sh` take the loop as `SL_LOOP_OUT` and `SL_LOOP_IN`, the output played into and the input it comes back on; `SL_LOOP_CH` still sets both.
- `make hwtest` records its results under the names the four Rane drivers share, listed in `tools/hwtest-tests.txt`; `check-package.sh` (check 11) fails if hwtest records a name the list doesn't have. Results from before this change used these names:
  - "SL4Api, arm64" → "Api framework, arm64" (SL4Api in the detail)
  - "SL4Api, x86_64 (Rosetta)" → "Api framework, x86_64 (Rosetta)" (SL4Api in the detail)
  - "sample rate is the box's" → "sample rate" (the rate, and the change asked from the Mac refused, in the detail)
  - "thru switching, decks 1-4" → "thru switching"
  - "input peaks (sl4panel stream)" → "input peaks"
  - "box's rate control followed" → "the rate set at the box followed"
  - "thru and rate after the Mac sleeps" → "after the Mac sleeps"
  - "volume and mute survive a replug" → "settings survive a replug"
- `tools/hwtest.sh` is one body shared by the four Rane drivers, with a device block between two `# ====` rules at its top, as `tools/validate.sh` has: the SL 4's names, USB IDs, channel and deck counts, its rates and SAMPLE RATE switch, the driver's log lines, and hooks for the SL 4's own tests. `tools/shared.txt` lists it with the names its block sets, and `tools/hwtest-tests.txt`, so `check-package.sh` (check 16) fails on a mismatch; check 11 asks for one header line naming when the steps at the box come.
- `make hwtest` covers both rates in one run: the tests that depend on the rate (restarts, stale audio at stream start, the glitch tests, IO buffer sizes, and in a debug build the capture packet sizes and pad bytes, the early capture read and the fault hooks) run at the box's rate, each result's detail starting with its rate; the steps at the box start with the SAMPLE RATE switch set to the other rate (in place of the switch to the other rate and back), and after the last step those tests run again at the new rate, with nobody needed. The run now ends at the new rate. `make validate` no longer has an other-rate pass.
- `make hwtest`'s progress labels and the times its header and `make validate`'s prologue give come from the device blocks, and say "not yet timed" until a run on the SL 4 measures them with this body.
- `make hwtest` streams the driver's log to a file for its whole run, synced to disk every second, and its checks read the driver's lines from there, so a crash can't take the last lines; under `make validate` it reads validate's stream instead of starting a second. The driver's log lines the checks look for are declared once, as `LOG_*` keys in hwtest's device block, which validate reads; one a driver doesn't log is reported "not checked".
- `tools/hwtest.sh --help` prints what it tests and how, from its header.
- `make hwtest` checks the channels CoreAudio publishes for the box, 10 in and 10 out, and that a capture stream delivers 10 ("channels", with `devprobe` and `chrec`); `make validate` no longer runs that `chrec` check as an extra check.
- `make hwtest`'s "status" also gives the SL 4's USB socket this Mac is on, as before; Deck 2's PHONO / CD flip at the box is its own result ("Deck 2 PHONO/CD flip"), before "report types the driver doesn't know (BOX-02)".
- `make hwtest` with a debug build runs `tools/latency/stopstress.sh` (from the SL 2 and SL 3), with or without the loopback cable: 50 short streams, each stopped after a 20 ms USB stall, the driver's host process surviving them all ("stops under stress").
- `make hwtest`, while the box is unplugged in the idle replug, checks that `sl4flash --check` finds no SL 4 ("check while unplugged"; SKIP with no firmware image installed), only when no Rane device is on USB, by `tools/firmware/rane-attached.sh`; `make hwtest` builds `sl4flash` for it.
- `tools/latency/bin/startcheck` takes the output and input channels apart (`startcheck <device> <out-ch> <in-ch> [runs]`, the Sixty-series' form), and `make hwtest` gives it the loop's output and input; on the SL 4 they are the same channel.
- `make hwtest`, in step 1, checks that the box runs the firmware `sl4flash` would write ("firmware is the one the flasher would write": `sl4flash --check`, which only reads the box, has nothing to do; it compares versions only, as the SL 4's firmware sections can be read only in its updater; SKIP with no firmware image installed, or when the box runs newer firmware than the image).
- `make hwtest`'s first result in step 1 is the installed driver's transaction-list check ("transaction lists, the installed driver"), which it ran before any stream, naming the slices it checked.
- `make hwtest` on a box in its firmware updater says what the panel found and how to put it right: "The SL 4 can't be tested: its status says the box is in its firmware updater, so it has no audio. To put it right: ./sl4flash --update (tools/firmware/README.md)."
- `make hwtest` has a record for the drivers whose rate the Mac sets, "thru held across a rate change" (decks kept off thru while a stream runs across a rate change); on the SL 4, whose rate the box sets, it is SKIP.
- `make validate` looks for the box only at its own USB ID, 1CC5:000F, as hwtest does: a box at its alternate, 1CC5:0010 (after command `0x1a`), which the driver doesn't open, is "not run". The test kit and the diagnostic still report a box at 0010.

### Added
- `tools/shared.txt` lists the files the four Rane drivers share (the shared texts and scripts, the Spanish wrappers, the language snippet, and validate's, the test kit's and the diagnostic's bodies outside their device blocks) with their md5s, and the names each device block must set; `make package` fails when one doesn't match (check-package's check 16).
- A script that runs `sl4flash` or `sl4dump` for test first checks that no Rane device is attached (`tools/firmware/rane-attached.sh`, from the SL 3), and stops if it can't tell; `make flashargstest` tests the check against a stand-in `ioreg`.
- `sl4flash --check` (and `--update` without `--force`), when the box already runs the image's version, prints its verdict last, in one line ("the box already runs 1.02, the image's version: nothing to do"), after the note on the boot program's check: the last line was the note's second half, and hwtest records the last line.
- `make kittest` (`tools/kit/kittest.sh`, shared with the SL 2 and SL 3): the test kit's Serato step, the diagnostic's Serato list, and validate's Serato step and driver-log check, with stand-ins; it needs no box and opens no app.

### Fixed
- The test kit's waits for a change (connecting the SL 4, the SAMPLE RATE switch in the Serato step, the USB cable to USB A) took up to twice the time their prompts gave, because bash 3.2's `read` returns the same status when its second runs out as at the end of its input; they now count the seconds gone, as in the SL 2's.
- The test kit found Serato DJ Pro 2.5.5 only as `/Applications/Serato DJ Pro.app`, so on a Mac where the 2.5.5 copy has another name or sits beside a later version it skipped its Serato step ("isn't installed"). The kit and the diagnostic now find every copy by its bundle ID (`com.serato.seratodj`): the kit names the 2.5.5 copy to open, skips with the versions found when there is none, and skips when another version was opened; the diagnostic lists every copy with its version.

## [1.4.2] — 2026-12-08

### Changed
- The installer and its title follow the Mac's language, in English or Spanish, and the instructions and the Terminal commands come in both, as in the SL 2, SL 3 and Sixty-series drivers (`docs/LOCALISATION.md`).
- The download is one folder, `Rane-SL4-Installer`, English first: `README.txt` and the commands `Install`, `Uninstall`, `Control-Panel`, `Test-Kit` and `Diagnostic-Capture.command` at the top, and in `Español/` the Spanish instructions (`LEEME.txt`) and the Spanish commands (`Instalar`, `Desinstalar`, `Panel-de-Control`, `Pruebas`), each of which runs its English twin in Spanish. Each set of instructions opens with which one to run. The commands speak the language of their folder, not the Mac's; the installer still follows the Mac's language. `check-package.sh` checks the layout exactly (check 14).
- `README.txt` and `LEEME.txt` say what to do when macOS blocks the first command or the package ("IF MACOS BLOCKS IT" / "SI MACOS LO BLOQUEA": on macOS 15 and later "Done", then "Open Anyway" in Privacy & Security, then "Open Anyway" again, as macOS 27 showed it), in place of right-click → Open, which macOS 15 removed; the release notes say it too, as in the Sixty-series driver.
- The installer's Welcome pages and the instructions name the decks' input switches PHONO / CD, as printed on the SL 4.
- `sl4panel status` shows the box's rate ("Box Rate") only when the box answers its rate query, as the SL 2's panel does, and no longer shows the driver's last-known rate in its place.
- The install and uninstall commands and the instructions say to approve it when macOS asks (with your Mac's password or Touch ID), not to type a password: with Touch ID set up for `sudo`, there is no password to type.
- `make package` runs `tools/check-package.sh`, which checks the package and the zip as the SL 2, SL 3 and Sixty-series drivers do (checks 1-9, 11 and 12 of their shared list): the payload, the versions, every binary's architectures, macOS and signature, the stub kext's version, the scripts, the tools and the zip, the installer's languages, hwtest's prompts and the one-line CHANGELOG.
- `tools/check-package.sh` also checks the test kit: the zip holds it with its version stamped in and no firmware tool (check 6), its messages in both languages (check 8), and its prompts in the shared format (check 11).
- The test kit and diagnostic (`tools/kit/sl4kit.sh`, `sl4diag.sh`) are the SL 2's shared kit body with the SL 4's device block and hooks, as in the other SL drivers. The prompts and their question IDs are unchanged; the kit now asks for the tone and the PHONO / CD flip before the socket and power questions, and the tone's result no longer repeats the USB port, which `guided.socket` records.
- At its end the test kit says "A Finder window opens with the zip selected." and opens one on the Desktop with the results zip selected, as the SL 2's does.
- `make hwtest` follows the test design goals (`docs/TEST-DESIGN.md`), as the SL 2's does: no list of the steps at the box and no Enter gate (the first step, the SAMPLE RATE switch, waits for someone to come); no step to unplug the loopback cable (a loop through it is harmless); each prompt leads with the instruction, naming the box's labels (the SAMPLE RATE switch on the back, the AUX sockets, the USB B socket), with its wait and step id on the next line; waits of 300 s; a step nobody does is SKIP, not FAIL, with the unplug and replug seen in the USB registry, so only what the driver does can fail; and a summary to paste, with each failure's reason, what wasn't tested and why, and the configuration.
- `restartcheck.sh` says "not run" (exit 2) when there's no device or driver, rather than FAIL, and says it reads the rate once.
- The latency tools stop, saying so (exit 3), if the device goes away or its rate changes while they run, rather than report nonsense after it. They report as they go: line-buffered output, progress every 10 s in a terminal, and a Ctrl-C that keeps the results so far, marked "cut short". `meters <device> <seconds> <every>` prints a line per interval.
- The version is kept only in `VERSION`: `make install` stamps it into the installed driver's Info.plist, as the package and the control panel build already do, so a release changes only `VERSION` and the CHANGELOG, as in the SL 2 and SL 3 drivers.

### Added
- `make validate` (`tools/validate.sh`): a whole validation pass in one terminal window, which asks for administrator approval once, as in the SL 2, SL 3 and Sixty-series drivers. It opens with the setup (the loopback on Deck 1 by default, its PHONO / CD switch on CD) and when you're needed, from a measured run's times, and waits for ENTER; then it checks the setup from the level of a tone through the loopback (the SL 4 doesn't report its PHONO / CD switches), and says what to change until it's right. Each step's line gives the time it started. It captures the driver's log itself, installs the debug build and then the release package, runs hwtest, checks the installed package against its payload and the round trip, ends with the steps at the box, and prints one summary to paste. hwtest also runs `sl4panel stream` through the loopback (the tone's input peak), lists any report type from the box the driver doesn't know, checks 1000 status reads after its two replugs, once the steps at the box are over (">>> That's all the steps at the box."), and says at its start when its steps at the box come (from measured times), with the time on each section's header.
- `make hwtest`'s steps at the box end with Deck 2's PHONO / CD switch to PHONO and back, seen on Deck 2's input while a silent stream keeps the deck off thru, or ended with Enter, and its BOX-02 line says whether the flip was seen and which report types the driver didn't know were logged during it.
- The community test kit in the download: `Test-Kit.command` (in Spanish, `Español/Pruebas.command`) checks the driver on a tester's SL 4, asks a few short questions, and writes one zip of results on the Desktop, with the diagnostic in it; `Diagnostic-Capture.command` (English only) writes one diagnostic file for a Bug report, also before installing. Neither keeps personal details or writes the box's firmware, and the kit plays only quiet tones (`docs/COMMUNITY-TESTING.md`).
- `sl4panel stream [seconds] [1-4|aux]`: streams silence, or a quiet tone on one output, and prints each input's peak every second; it stops, saying so, if the SL 4 goes away or its rate changes.
- The driver logs a report from the box of a type it doesn't know, once per type per connection, so a test can see whether a switch it doesn't follow (PHONO / CD) sends one.
- GitHub issue forms: "SL 4 test report" (attach the kit's zip) and "Bug report" (attach the diagnostic).
- `docs/OPEN-QUESTIONS.md`: every open question about the SL 4, one row each, with where it is used and how a test run answers it (automatic, a simple step, a special setup, unsafe, or none).
- `docs/SL4-COMMANDS.md`: the socket printed USB A is port index 0, now measured, so open question USB-01 is answered; on USB A the box connects and streams (USB-02 still asks about its audio); and with no driver installed the box drops off USB about every 5.4 s until a host selects its configuration, which is expected.
- `sl4panel watch [seconds]`: the box's reports as they arrive, after a state dump, each with its time, bytes and meaning; a note or report type the SL 4 isn't known to send is marked.
- `CONTRIBUTING.md`: how to set up, build, install a development build, read the log, test with and without a box, and send a pull request, shared with the other Rane drivers but for its per-device lines. `AGENTS.md` keeps the rules and what's known about the box, and `docs/PHRASES.md` the wording every text shares (`check-package.sh` check 15 fails on a retired phrase). The README points to it.

### Fixed
- The installer package and `Uninstall.command` restart the Mac's audio with AirPlay's helper (`AirPlayXPCHelper`), which can otherwise keep it busy and the Mac slow, the keyboard and mouse included; `tools/install-sl4.sh` and `restart-audio.sh` already did.
- `sl4panel` with no SL 4 on USB says "No SL 4 connected." without calling CoreAudio, so it never waits on a slow coreaudiod or adds to its load; the output and exit code are as before.
- The Terminal tools in `/usr/local/bin` (`sl4panel`, `sl4dump`, `sl4flash`) are signed in both slices: the x86_64 slice was unsigned (the linker signs only arm64). Found by `check-package.sh`.
- `check-package.sh` check 5 parses every script with macOS's own `/bin/bash` (3.2), which a tester's Terminal runs, not the first bash on the PATH (a newer bash parses what 3.2 refuses), as the Sixty-series driver does.
- `Test-Kit.command` and `Diagnostic-Capture.command` run the kit with macOS's own `/bin/bash`, and the kit runs the diagnostic with it, not the first bash on the PATH, which on a tester's Mac can be a newer one the checks never ran; `check-package.sh` check 13 fails a command that runs bash from the PATH, and its own runs of the commands use `/bin/bash`, as in the Sixty-series driver.
- The commands end with exit status 0 when their closing "Press ENTER" read meets the end of input (stdin closed, or run from a script), not 1 after a finished run; check 13 checks it, and check 8 counts only the files whose language snippet it compares.
- The Terminal commands get past their screen clear when there is no screen to clear (no TERM, or TERM=dumb: sudo from a script, ssh): `Install.command` and `Uninstall.command` stopped there, silently, having done nothing. `check-package.sh` check 13 checks each command in the zip, as the Sixty-series driver does.
- When a stream stops, the driver aborts its USB transfers a second time once its own work has finished, so a transfer queued in the moment the stream stopped is never left behind when the audio interfaces are released, as the SL 2 and SL 3 drivers do.
- `chrec` (`tools/latency/`) keeps up to 32 channels of each frame, not 8, so it records all ten of the SL 4's inputs, Aux (channels 9-10) included, as the SL 2's does.
- The SL 4 Control Panel app runs on macOS 12 Monterey, as the driver does (it needed macOS 13), as the SL 2's and SL 3's do. On macOS 12 its rows and window are laid out without the macOS 13 form style.

## [1.4.1] — 2026-12-04

### Changed
- Every buffer the driver and `sl4flash` hand to USB comes from IOUSBHost's `ioDataWithCapacity:`, as Apple recommends, instead of the heap: capture's per stream, the HID interface's for the connection. `make check-kernel-buffers` (run by `make plugin`) checks for heap IO buffers, as well as the transaction lists' alignment.
- The early capture read counts arrived frames by the SL 2's `0xFF` fill, in place of the SL 3's template. The SL 4 writes each capture sample's pad byte as 0 (measured at 48 and 96 kHz, and checked by `make hwtest` in the debug build: "capture pad byte is 0").
- `sl4flash` writes the SL 4 only when told to by name: exactly one action, `--update`, `--check` (or `--dry-run`) or the untested `--leave-updater`. With no action it prints its usage and does nothing. `--force` goes only with `--update`, and `--yes` not with `--check`.
- Every build logs one error line at stream stop if the box's capture data broke the early read's assumption (a pad byte that isn't 0).
- `make hwtest`: the steps at the box come last, behind one gate, with the whole list printed first and every prompt naming the SL 4's sockets and switch by their labels. It and `restartcheck.sh` check that the driver's own host process ("Core Audio Driver (SL4Device.driver)") survives, not only coreaudiod.
- `dptest.sh` loads the memory system (`memload`), not only the cores.

### Fixed
- The decks no longer pass thru for a few hundred ms when a client stops and restarts its stream (Serato DJ Pro 2.5.5 does at launch and after a replug): thru at a stop waits 1 s, and a stream starting in that time cancels it. After a replug, the decks' routing goes to the box as soon as it is open, before its status is read.
- Playback data from an app that isn't audio (not a number, or beyond +24 dBFS) plays as silence on that channel for that IO buffer, in place of a full-scale buzz, and the log says how much there was. Serato DJ Pro 2.5.5, left running across a SAMPLE RATE change, wrote such data. `make mixtest` checks it on the Mac, with no box.
- At a SAMPLE RATE change the stream pauses for 0.35 s, so Serato DJ Pro 2.5.5 notices the change and reconnects at the new rate. Before, the pause was about 0.25 s and it did so at about one change in four.

### Known issues
- **Moving the SAMPLE RATE switch while Serato DJ Pro 2.5.5 is running:** Serato DJ Pro should reconnect at the new rate and show its sample-rate message. If it doesn't, restart it.

## [1.4.0] — 2026-12-03

The SL 2 and SL 3 drivers' work (pepeleedj/Rane-SL2-Macos-ARM-Driver and Rane-SL3-Macos-ARM-Driver, v1.4.0) ported to the SL 4, with the SL 4's protocol worked out from Rane's SL4 driver 2.0.1f1 and firmware 1.02 (`docs/SL4-COMMANDS.md`). **Tested on one SL 4** (firmware 1.02, its USB port B, an Apple Silicon Mac) at 48 and 96 kHz, and with Serato DJ Pro 2.5.5, its timecode control (ABS, REL and THRU) included: `docs/SL4-AUDIO-ENGINE.md` gives the results ("Results") and what is left to check ("Still open"): the box's USB port A, two computers on ports A and B at once, an Intel Mac, and a real firmware update.

### Added
- **The SL 2 driver's low-latency engine** in `SL4Device.driver`: deep-scheduled late-write playback, a timeline that follows the box's clock, capture placed on the timeline with gaps filled, the early capture read (with the SL 3's fill template, as the SL 4's pad byte is not known to be 0), input health and the input safety offset setting (`sl4panel safety`), stream teardown on the USB queue, and a debug build (`make plugin DEBUG=1`) with test hooks (`sl4dbg`).
- **The device follows the box's sample rate** (48 or 96 kHz, chosen on the SL 4): read with `0x4A` at connect and in the settle check, followed through a configuration change when the box reports a change (`0x4B`). Only the box's rate is offered.
- **Thru on all four decks** (notes `0x5C`–`0x5F`), the state dump at connect, and the decks' routing kept across a replug mid-stream.
- **Settle check**: thru and the rate are checked again 2 s after the box is opened and 4 s after the Mac wakes.
- **The box's two USB ports**: which one this Mac is on and whether a computer is on the other (`0x45`, and the `0x46` / `0x49` reports), in the status, `sl4panel` and the control panel.
- **Boot mode**: a box in its firmware updater (bcdDevice `0x9900`) is left to the firmware tools and reported in the status.
- **Output volume and mute**, master and per channel (10), in the driver.
- **SL 4 Control Panel.app** (macOS 13+): thru for decks 1–4, level meters, output volume, the sample rate, the USB ports, the input safety offset, and the firmware version in red when older than 1.02. Its icon, and the installer's background, are the SL 4's front and top panels as they are on the box.
- **Firmware tools** (`tools/firmware/`): `extract-sl4-firmware.py` (from Rane's `RaneSL4_2.0.1f1.pkg` or its SL4Api, validated as Rane's `IsValidFirmwareImage` does), `sl4flash` (Rane's update sequence), and `sl4dump` (read-only status, and the flash summary table of a box in its updater).
- **Tests:** `make hwtest` (the hardware tests in one run), `tools/latency/` (round-trip latency and glitch tests), `sl4apitest` (SL4Api as Serato DJ Pro 2.5.5 calls it).
- **`make package`**: the installer package and zip built from source, with no Rane binaries.
- **Docs:** `docs/SL4-AUDIO-ENGINE.md` (design, bug catalogue, what to check on hardware), `docs/SL4-COMMANDS.md` (the box's protocol, image format and update sequence, from Rane's binaries), `docs/usb-descriptors.txt`, `AGENTS.md`.

### Changed
- `SL4Api.framework` matches Rane's 2.0.1f1 export for export (handles, return codes, signatures, callbacks from the box's reports, the bridge packets between the two ports' computers).
- `sl4panel` works through the driver, so it works while the driver runs.
- Channel names: Deck 1–4 and Aux, on channels 1–8 and 9–10 (measured on a box).
- The box's interfaces are no longer offered to other drivers, and the driver takes the HID interface back if macOS's HID driver holds it.

### Removed
- 44.1 kHz and the `0x31` rate command (the SL 4 has neither).
- The `0x37` heartbeat: the SL 4's USB chip answers it alone, and Rane's driver never sends it.
- Rane's "SL 4 Audio Control Panel" System Settings pane from the installer (the app replaces it).

### Fixed
- No isochronous transaction list crosses a memory page: one that did could panic macOS in Apple's XHCI driver. Each list is a 256-byte block aligned to 256 bytes, which `make plugin` and `make hwtest` check (`tools/check-txlists.sh`).
- 520-byte packets (13 frames, for 96 kHz) in place of 280.
- The firmware version from `0x01` (`0x10` and `0x04`, from other Rane boxes, are not SL 4 commands).
- The reported latency matches the measured round trip at 96 kHz too (the output stream's latency is 0.6 ms, in place of 32 frames).
- The SL 4 has its own HAL clock domain (`'RAN4'`), not the SL 2's, so macOS doesn't take an SL 2 and an SL 4 on one Mac as sharing a clock.
- No stale audio at stream start: the box sends the end of the previous stream's audio again when capture restarts, and sometimes a packet of an odd length; the driver discards a stream's first millisecond of capture, and ignores packets that aren't whole frames of a size the box uses, as Rane's driver does.

### Known issues
- **Moving the SAMPLE RATE switch while Serato DJ Pro 2.5.5 is running** can leave Serato DJ Pro working at the old rate: the SL 4's outputs may then carry a continuous buzz, even with nothing playing, until the switch is moved back or Serato DJ Pro is restarted. Set SAMPLE RATE before starting Serato DJ Pro, or restart it after a change. The driver itself follows the switch: an app that keeps playing across the change gets clean output at the new rate.
- After a USB replug while Serato DJ Pro is running, or when SAMPLE RATE changes, the decks can pass the turntable signal through for a fraction of a second before Serato takes them back. A later release removes this.

## [1.3.0] — 2026-11-10

- Ultra-low-latency audio engine, CoreAudio volume/mute controls and hot-plug reconnect (pepelee, with Ben XO), ported from the SL 2 and SL 3 drivers.
