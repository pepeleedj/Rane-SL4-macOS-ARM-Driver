# Changelog

All notable changes to the Rane SL4 macOS ARM Driver project are documented in this file.

## [Unreleased]

## [1.4.2]

### Changed
- The installer, its title, the Terminal commands (`Instalar-`, `Desinstalar-` and `Panel-Control-SL4.command`) and the instructions follow the Mac's language, in English or Spanish, as in the SL 2, SL 3 and Sixty-series drivers (`docs/LOCALISATION.md`). `README-INSTRUCTIONS.txt` is the English instructions, beside `LEEME-INSTRUCCIONES.txt`; the file names stay as they are.
- The installer's Welcome pages and the instructions name the decks' input switches PHONO / CD, as printed on the SL 4.
- `make package` runs `tools/check-package.sh`, which checks the package and the zip as the SL 2, SL 3 and Sixty-series drivers do (checks 1-9, 11 and 12 of their shared list): the payload, the versions, every binary's architectures, macOS and signature, the stub kext's version, the scripts, the tools and the zip, the installer's languages, hwtest's prompts and the one-line CHANGELOG.
- `tools/check-package.sh` also checks the test kit: the zip holds it with its version stamped in and no firmware tool (check 6), its messages in both languages (check 8), and its prompts in the shared format (check 11).
- `make hwtest` follows Ben's test design goals, as the SL 2's does: no list of the steps at the box and no Enter gate (the first step, the SAMPLE RATE switch, waits for someone to come); no step to unplug the loopback cable (a loop through it is harmless); each prompt leads with the instruction, naming the box's labels (the SAMPLE RATE switch on the back, the AUX sockets, the USB B socket), with its wait and step id on the next line; waits of 300 s; a step nobody does is SKIP, not FAIL, with the unplug and replug seen in the USB registry, so only what the driver does can fail; and a summary to paste, with each failure's reason, what wasn't tested and why, and the configuration.
- `restartcheck.sh` says "not run" (exit 2) when there's no device or driver, rather than FAIL, and says it reads the rate once.
- The latency tools stop, saying so (exit 3), if the device goes away or its rate changes while they run, rather than report nonsense after it. They report as they go: line-buffered output, progress every 10 s in a terminal, and a Ctrl-C that keeps the results so far, marked "cut short". `meters <device> <seconds> <every>` prints a line per interval.

### Added
- `make validate` (`tools/validate.sh`): a whole validation pass in one terminal window with one sudo prompt, as in the SL 2, SL 3 and Sixty-series drivers, with the loopback on AUX by default. It captures the driver's log itself, installs the debug build and then the release package, runs hwtest, checks the installed package against its payload and the round trip, ends with the steps at the box, and prints one summary to paste. hwtest also runs `sl4panel stream` through the loopback (the tone's input peak), and lists any report type from the box the driver doesn't know.
- `make hwtest`'s steps at the box end with Deck 2's PHONO / CD switch to PHONO and back, seen on Deck 2's input while a silent stream keeps the deck off thru, or ended with Enter, and its BOX-02 line says whether the flip was seen and which report types the driver didn't know were logged during it.
- The community test kit in the download: `Pruebas-Rane-SL4.command` (tests) checks the driver on a tester's SL 4, asks a few short questions in English or Spanish, and writes one zip of results on the Desktop; `Diagnostico-Rane-SL4.command` writes one diagnostic file. Neither keeps personal details or writes the box's firmware, and the kit plays only quiet tones (`docs/COMMUNITY-TESTING.md`).
- `sl4panel stream [seconds] [1-4|aux]`: streams silence, or a quiet tone on one output, and prints each input's peak every second; it stops, saying so, if the SL 4 goes away or its rate changes.
- The driver logs a report from the box of a type it doesn't know, once per type per connection, so a test can see whether a switch it doesn't follow (PHONO / CD) sends one.
- GitHub issue forms: "SL 4 test results" (attach the kit's zip) and "Bug report" (attach the diagnostic).
- `docs/OPEN-QUESTIONS.md`: every open question about the SL 4, one row each, with where it is used and how a test run answers it (automatic, a simple step, a special setup, unsafe, or none).
- `sl4panel watch [seconds]`: the box's reports as they arrive, after a state dump, each with its time, bytes and meaning; a note or report type the SL 4 isn't known to send is marked.

### Fixed
- The Terminal tools in `/usr/local/bin` (`sl4panel`, `sl4dump`, `sl4flash`) are signed in both slices: the x86_64 slice was unsigned (the linker signs only arm64). Found by `check-package.sh`.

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
