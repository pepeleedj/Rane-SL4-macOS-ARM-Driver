# Contributing to the Rane SL 4 macOS driver

Guidance for anyone changing this repository, human or AI agent. It records the coding standards the
code follows and the lessons that cost real time to learn, so that later work stays consistent with it.
The design and the bug history are in `docs/SL4-AUDIO-ENGINE.md`; the box's command protocol is in
`docs/SL4-COMMANDS.md`. Read both before changing the driver. The driver shares its engine with the SL 2
and SL 3 drivers (pepeleedj/Rane-SL2-Macos-ARM-Driver and Rane-SL3-Macos-ARM-Driver), whose
`docs/SL2-AUDIO-ENGINE.md` holds the engine's own bug catalogue; keep the drivers' shared code the same
where the hardware allows, so they can later share one code base.

**The driver has been tested on one SL 4** (firmware 1.02, on its USB port B only), at 48 and 96 kHz:
`docs/SL4-AUDIO-ENGINE.md` "Results" gives what was checked, and "Still open" what wasn't;
`docs/OPEN-QUESTIONS.md` lists every open question, with how a test run answers it. The rest of
what is known about the box comes from Rane's driver, API and firmware (`docs/SL4-COMMANDS.md`, which
says what is "read" from code, "inferred" or "measured"). Treat an SL 4 fact as unconfirmed until it has
been checked on a box, and say in the docs when it has.

## What is here

| Path | What it is |
|---|---|
| `plugin/SL4Device.m` | The driver: a CoreAudio HAL plug-in (runs inside `coreaudiod`) that drives the box over IOUSBHost |
| `plugin/SL4Status.h` | The driver's status packet (`'sl4s'`), shared by the driver and every client |
| `tools/SL4Api.m` | A replacement for Rane's `SL4Api.framework`, used by Serato DJ Pro 2.5.x and Rane's control panel |
| `tools/sl4panel.m` | Command-line status and control, the box's reports (`watch`), and a test stream (`stream`) |
| `tools/controlpanel/` | The SL 4 Control Panel app (SwiftUI) |
| `tools/SL4Passthrough.{h,m}` | Shared client for the driver's HID passthrough (`sl4h`) |
| `tools/sl4dump.m`, `tools/firmware/` | Read-only status and flash-table dump, the firmware extractor and the flasher |
| `tools/latency/` | Loopback latency and glitch tests (`make latency`), with a README |
| `tools/hwtest.sh` | The hardware tests in one run (`make hwtest`) |
| `tools/validate.sh` | A whole validation pass in one window: debug build, release package, hwtest, one summary (`make validate`) |
| `tools/kit/` | The community test kit and diagnostic, in the download for SL 4 owners (`docs/COMMUNITY-TESTING.md`, built from `docs/OPEN-QUESTIONS.md`) |
| `tools/sl4apitest.c` | SL4Api checked as Serato DJ Pro 2.5.5 calls it (`make apitest`) |
| `tools/install-sl4.sh` | Installs a local build over an installed package and restarts what goes stale |
| `Installer/` | The end-user scripts and instructions shipped in the package, in English and Spanish following the Mac's language (`docs/LOCALISATION.md`), and the package builder |

`make` builds everything; `make plugin` is the release driver and `make plugin DEBUG=1` adds the
diagnostics and debug commands.

## Safety first

- **Some HID commands rewrite the box's flash or change how it enumerates** (marked ⚠ in
  `docs/SL4-COMMANDS.md`). `0x17` is **not** a query: it invalidates the firmware's summary table, and the
  box restarts in its firmware updater (bcdDevice `0x9900`) and stays there, at every power-up, until it is
  reflashed. `0x14` writes flash (erasing a whole sector at its first page), `0x16` finishes an update and
  restarts the box, `0x1a` reconnects it under another product ID (`0x0010`). Never send them to a working
  box to "see what happens".
- **Recovery is over USB, according to the analysis of Rane's code**: the updater lives in flash sectors it
  refuses to write, and checks every section's CRC at each reset, so an interrupted update leaves the box in
  the updater, where `sl4flash` can write it again. This has not been tried on a box. `sl4flash` keeps
  Rane's sequence; keep its checks in any change to it. It writes only when told to by name
  (`--update`, or the untested `--leave-updater`; with no action it prints its usage and does nothing).
  Never run it, or `sl4dump`, with a box attached, not even to read a version, unless it's a step in an
  approved run plan: identify a build with `strings` or the build log.
- **There is no way to read the firmware back**: `0x15` reads only the summary table, and only in the
  updater. Don't write tools that pretend to verify more than that.
- **Don't add gates the official software doesn't have.** The passthrough forwards these commands as
  Rane's driver does; protection belongs in documentation and in the tools, not in a driver-side filter.
- **Never commit Rane's firmware or binaries**: extracted images, disassembly, `SL4Api` binaries. They
  stay in git-ignored or local directories.
- **A transaction list that crossed a memory page crashed macOS** inside Apple's XHCI driver (bug
  catalogue entry 11). The driver aligns its lists so none can cross one, and `make check-txlists`
  enforces it. Keep that check passing. Hub depth isn't a known cause: test results record it, nothing
  more.

## Facts about the box

From Rane's binaries, and checked on a box where it says so (`docs/SL4-COMMANDS.md` gives the evidence
for each).

- An ARM7 main processor (NXP LPC2148-class) with an FPGA, and a Cypress FX2 on each of the box's two USB
  ports (A and B, for two computers). The FX2 answers a few commands itself and passes the rest to the ARM,
  a few ms each.
- Isochronous endpoints `0x06` OUT and `0x82` IN (implicit feedback), **520-byte** packets: up to 13 frames
  × 10 channels × 4 bytes (24-bit samples in the top three bytes). 5–7 frames per microframe at 48 kHz,
  11–13 at 96 kHz.
- **The box chooses its rate, 48 or 96 kHz**, with the SAMPLE RATE switch on its back [measured: photos of one box] (an input on the
  ARM, P0.29). There is no 44.1 kHz and no command to set the rate: `0x30`/`0x31` answer `0xFF`. Read it
  with `0x4A`; the box reports a change with `0x4B`. The device follows the box, while idle and
  mid-stream (checked).
- Thru for decks 1–4 is notes `0x5C`–`0x5F` through `0x41` (Note On = thru, checked on a box: the
  front THRU lamps follow), confirmed by `0x40` reports;
  `F0 17 04 F7` dumps their state and note `0x60`. Aux has no thru. Reports need `0x36` with `[5]` exactly 1.
- The input switches (a four-way DIP switch on the front, PHONO or CD = line for each deck [measured: photos of one box]) are not
  reported.
- The channel order: decks 1–4 on channels 1–8 (left, right) and Aux on 9–10, in and out. The
  descriptors say only "CH1".."CH10"; the order was measured with a loopback cable on each jack.
- The firmware version comes from HID `0x01` (1.02, the last Rane published: `tools/firmware/README.md`); bcdDevice says running firmware (`0x0100`)
  or the updater (`0x9900`). The serial string `"RH.01.00"` is the same on every box.
- The box doesn't check the `0x37` challenge (the FX2 answers it alone). The driver doesn't send it, and
  the box plays USB audio without it (checked: `hwtest`'s glitch test).
- Rane's own `SL4Api.framework` and control panel are the reference for what clients expect: match their
  function signatures and behaviour (from their disassembly), not what seems reasonable.

## Platform lessons (CoreAudio HAL and IOUSBHost)

The full list is under "Platform facts worth knowing" in `docs/SL4-AUDIO-ENGINE.md`. The ones that shape
the design:

- **Real-time completion handling is not available from user space**, and USB completion delivery stalls
  for 5–30 ms regardless of priority. Never design so that audio depends on a completion arriving on
  time: playback keeps a deep schedule of queued transfers and writes audio into them late.
- **Clean up on the USB queue.** Teardown runs on the driver's serial queue (`dispatch_sync`), and work
  from a stopped stream checks the stream generation before touching anything. Release
  `ioDataWithCapacity:` buffers before the next stream claims the interface.
- **Respect the HAL's contracts**: clamp every property write to the caller's `inDataSize`; declare custom
  properties in `kAudioObjectPropertyCustomPropertyInfoList`; keep the zero-timestamp period at or above
  the documented minimum; change the sample rate through the configuration-change handshake; send
  `PropertiesChanged` when the device list or owned objects change.
- **Report latency you have measured** with `tools/latency/rtlat`, not latency you have calculated.
- **The HAL reads safety offsets only at device setup**, so test changes to them after restarting
  `coreaudiod`.
- After `killall coreaudiod`, Control Center, QuickLookUIService and AirPlayXPCHelper keep stale state;
  `tools/install-sl4.sh` restarts them. Judge a change only after that.
- **Memory handed to the kernel must not cross a page boundary.** That covers isochronous transaction
  lists, and anything the kernel wires or maps for a user client.
  - A transaction list that crossed a page crashed macOS in Apple's XHCI driver: three kernel panics in
    `AppleUSBXHCIIsochronousRequest::update`, bug catalogue entry 11.
  - Where a static array or a heap block lands changes with every build, so this can't be left to luck.
    The driver puts each list in a 256-byte block aligned to 256 (`TxList`), with `_Static_assert`s.
  - `make check-txlists` (run by `make plugin`, through `make check-kernel-buffers`, and by `make
    hwtest`) checks every architecture slice: the x86_64 slice has 4 KiB pages, the arm64 slice 16 KiB.
  - **Every IO buffer comes from IOUSBHost's `ioDataWithCapacity:`**, never the heap or the stack. That
    covers isochronous data, interrupt IN and OUT, and control requests. Apple recommends it: kernel
    memory the controller uses without bouncing.
    - Allocate each buffer on the interface it's used with, and release it with that interface's
      pipes: capture and playback per stream, HID for the connection.
    - A buffer the IO thread reads is released only once that thread is out of it (`cap_release`
      waits for the early reader).
    - `make check-kernel-buffers` fails if `plugin/` or `tools/firmware/` makes an `NSMutableData`
      itself.

## Coding standards

**Structure**
- Group code by subsystem with a prefix: `clk_` (timeline clock), `cap_` (capture), `dp_` (playback deep
  schedule), `usb_`, `hid_`, `dbg_`. Globals start with `g_`.
- Name protocol values: `SL4_CMD_*`, `SL4_NOTE_*`, `HID_REPORT_LEN` and friends, each with a comment
  giving the request and reply layout. No bare command numbers in code.
- Debug-only code goes behind `SL4_DEBUG` (`DBG_LOG`, `DBG_DO`, the `dbg_` block). The release build must
  stay quiet: log connect, disconnect, stream start and stop, rate changes, retries, refusals and errors,
  nothing per-cycle. The release build refuses debug commands (`0xF0` and above).
- Code that is replaced is removed from the tip in its own commit, so it stays findable in history. Don't
  leave dead paths or switches for old behaviour in the tip.
- Shared helpers live in one place (`SL4Passthrough`, `tools/latency/common.h`); don't copy them.

**Comments**
- Describe what the code does now and why. No code archaeology: not "the original code used…", "used to",
  "an early version…". Where a contrast helps, use a neutral cross-reference ("c.f. the SL 2, which uses
  `0x0100`"). Commit messages are where the history goes.
- Write for a first-time reader who wasn't part of the debugging: no "your box", no references to our own
  failed experiments, standard terms ("bootloader mode", "EP1 interrupt").
- In any function that reads as a procedure, put a one-line comment before each step saying what the next
  lines do. Lookup tables (the property switch statements) get one separator per section, not per case.
- Keep comments and docs true when the code changes; a stale comment is a bug.

**Docs**
- `docs/SL4-AUDIO-ENGINE.md` is the design record. A fix to the audio engine, connect/status handling or
  the client interfaces adds an entry to its bug catalogue (symptom → cause → fix → test → commit). A fix to
  the engine the SL 2 and SL 3 drivers share belongs in those drivers too.
- When moving content between documents, move it verbatim and check nothing was lost.
- Each CHANGELOG entry is one line, never hard-wrapped, including one ported from another driver; sub-bullets are one line each too. `grep -n '^  [^ -]' CHANGELOG.md` must print nothing.

**Tools**
- Test scripts print a clear PASS or FAIL. Match log lines on text that can't also appear in a counter
  line.
- Tools that only read the box go through the driver's passthrough, so they work while the driver runs.

## Commits and pull requests

- **One bug per commit.** The message gives the symptom, the cause, how it was found and how to test for
  it again. The history is used for regression hunting and as the guide for porting fixes between the
  SL 2, SL 3 and SL 4 drivers.
- **Sign every commit** (GPG). History rewrites with `git filter-branch` drop signatures; after any
  rewrite, check `git log --format=%G? main..HEAD` shows `G` for every commit.
- AI-assisted commits keep a `Co-Authored-By:` line but no session links.
- Stage explicit paths, not `git add -A`; local debug material must not slip in.
- Finish a branch locally (code, comments, build, diff review) before pushing. Once a branch is pushed,
  add follow-up commits rather than force-pushing.
- Keep PRs focused. README restructures go in their own PR. Don't rebuild the committed `.pkg`/`.zip`
  installers or change the version in a PR; the maintainer does that in a release (`docs/RELEASING.md`).
- A PR description says what was tested on hardware, on what, and what was **not** tested.

## Testing

- Hardware tests follow `docs/TEST-DESIGN.md`, the design goals the SL 2, SL 3, SL 4 and Sixty-series drivers share: automatic parts first, no gate, prompts that lead with the instruction, SKIP for a step nobody does, results as the run goes, and a summary to paste.
- Build both `make plugin` and `make plugin DEBUG=1`; build every tool you touched.
- Flasher changes: `make flashargstest` (sl4flash's argument rules, on a build that stops after parsing
  them: it reads no image and touches no device, so it's safe with a box attached).
- Install with `tools/install-sl4.sh` (needs `sudo`).
- **A validation run is one command:** `make validate` (`tools/validate.sh`), with the loopback cable in (AUX
  Out L to AUX In L by default; `SL_LOOP_CH=1` for Deck 1) and the package installed once before. It captures the driver's log with a periodic sync itself, installs the
  debug build and then the release package (one sudo prompt), runs hwtest and the package checks, ends with
  the steps at the box, and prints one summary to paste. The box chooses its rate, so a run covers the rate
  the SAMPLE RATE switch is at. `--package <pkg>` tests a given package; `--serato` adds a Serato DJ Pro 2.5.5 step.
- **During hardware runs, stream the driver's log to a file on disk.** A kernel panic loses the log
  held in memory, and with it the last seconds before the panic. For example, in one terminal:
  `script -q -F sl4.log /usr/bin/log stream --level debug --predicate 'subsystem == "com.rane.sl4"'`,
  and in another, `while true; do sync; sleep 1; done`. After a panic, read the panic report's
  process list (`processByPid`: what was running, its parent, its age) as well as the backtrace.
- `make hwtest` runs the hardware tests in one go; read `tools/latency/README.md` for the setup.
- Audio changes: a loopback cable from Deck 1 Out L to Deck 1 In L (channel 1), with deck 1's input
  PHONO/CD switch on CD (PHONO's preamp clips the test
  tones). Test at both of the box's rates, 48 and 96 kHz (set on the box). Then `tools/latency/dptest.sh` and
  `tools/latency/restartcheck.sh`, both PASS, and `rtlat` if latency could have changed. Use the debug
  hooks (`sl4dbg stall`, `sl4dbg errpkts`) to reproduce stalls and errors instead of waiting for them.
- Connect and status changes: unplug and replug while idle and while streaming; check Audio MIDI Setup
  and `sl4panel`.
- Client changes: `sl4apitest` (both slices), Rane's SL 4 control panel (Intel Macs only), and Serato DJ
  Pro 2.5.5 where possible, which loads `SL4Api`.
- The community test kit (`tools/kit/`) is for testers, not a gate. It asks only the auto and guided rows of
  `docs/OPEN-QUESTIONS.md`, never writes firmware or names a firmware tool (check-package's check 6), and
  each step names its question IDs. A new question takes a row there first, then a kit step if a tester can
  answer it safely.
- **Name channels so a reader can find them.**
  - Name a channel by the SL 4's own deck number (Deck 1–4, Aux).
  - Name a mixer channel by its position and its label ("the leftmost channel"), not "strip", and never
    by a Serato deck number alone: Serato's 4-deck numbering is a user setting (1-2 the left pair, or
    1-2 the centre pair).
  - Record the tester's Serato deck-numbering setting with the results.
- When testing with someone at the hardware, ask for each physical step explicitly (connect the
  loopback, flip a switch, replug), and order the tests so they need the fewest of those steps.
