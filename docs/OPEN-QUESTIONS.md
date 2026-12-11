# Open questions: what an SL 4 still has to answer

Tested on one SL 4 so far. Much of what the driver relies on was read from Rane's driver and firmware,
or inferred from them. This document lists every fact that is still open, one row per question, with how a
run answers it. It is the specification of the community test kit (`docs/COMMUNITY-TESTING.md`): the kit is
built from this table.

- **IDs** are `AREA-NN`. An ID is stable: a new question takes the next free number in its area, and an
  answered question keeps its ID, moves to "Answered" below, and its answer goes where "Used in" says.
- **Current belief** keeps the docs' evidence tags: [read] (from Rane's binaries or the firmware),
  [inferred], [measured] (on a box), [unknown].
- **Used in** gives each place where the answer would change the code or a doc: the file, then a marker in it
  that a search finds (a heading, a bug catalogue entry, a function, a name or a quoted phrase), never a line
  number, which goes stale. Places are separated by semicolons.
- **Kit step** names the steps of the community test kit (`tools/kit/sl4kit.sh`) that answer it. Its
  results file has one line per step, with the step, the question IDs and what was seen, and its
  configuration line has the driver's version.
- **How a run answers it** starts with one of:
  - `auto:` the kit measures it with no help;
  - `guided:` the tester does one simple thing, or answers one question, and the kit records the evidence;
  - `special (…):` it needs a setup most testers don't have: USB A, two computers, an Intel Mac, a
    firmware update. The kit offers the move to USB A as an optional step, and asks its Intel question only
    on an Intel Mac. Two computers aren't in the kit. A firmware update is never in it, and is done only by
    the maintainers, as an approved step;
  - `unsafe:` it needs a firmware write or an interrupted update. It is never asked of a tester, and stays
    open;
  - `none:` no tester's run can answer it: static analysis, or a maintainer's own build or tools.

## USB: the sockets and the link

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| USB-02 | Does everything work on USB A as on USB B: audio, thru, the rate switch? | Streaming at 48 kHz, and thru put back when it stops [measured: USB A, no audio heard]; the rest yes [inferred: one routing and one audio path for both ports] | `docs/SL4-AUDIO-ENGINE.md`, "Results", "on its USB port B (port A was not tested)"; `docs/SL4-AUDIO-ENGINE.md`, "Still open", "Port A, and two computers on ports A and B"; `README.md`, "Not yet tested:", "audio on the box's USB port A"; `docs/COMMUNITY-TESTING.md`, "1. What we want to find out, and why", "Does USB A work as USB B does?"; `AGENTS.md`, "on its USB port B only" | special (USB A): the kit's whole run with the cable in USB A | `guided.tone` (its port: `guided.socket`, `auto.status`), `special.usb_a`, `guided.tone.usb_a` |
| USB-03 | What does `0x0a` answer: 0 unconfigured, 1 full speed, 2 high speed? And at full speed (a USB 1.1 hub), does the box offer only its HID interface? | The values [inferred, as the SL 2 and SL 3]; HID only at full speed [inferred] | `docs/SL4-COMMANDS.md`, "Commands", `0x0a`; `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "Exact `0x0a` values"; `plugin/SL4Device.m`, `SL4_CMD_PORT_SPEED`; `plugin/SL4Device.m`, `refresh_hw_status()`, "At full speed the box offers only its HID"; `plugin/SL4Status.h`, `usb_link`; `tools/sl4panel.m`, `print_status()`, "USB Link" | auto: `sl4panel`'s "USB Link" against the speed the Mac's USB registry gives. special (USB 1.1 hub), optional: the same through such a hub | `auto.usb`; the USB 1.1 hub isn't asked |
| USB-04 | Is the box's USB identity the same on every SL 4: product `Rane SL 4`, vendor `1CC5`, product ID `000F`, bcdDevice `0x0100` when running, serial string `RH.01.00`? | Yes [read: the FX2 image's constants] | `docs/SL4-COMMANDS.md`, "Hardware, as seen from the firmware", "a constant, so the same on every box"; `AGENTS.md`, "Facts about the box", "The serial string"; `plugin/SL4Device.m`, `refresh_hw_status()`, "iSerialNumber"; `docs/SL4-AUDIO-ENGINE.md`, entry 3 | auto: the USB registry. The serial is recorded only as "`RH.01.00`" or "other", never its value | `auto.usb` |

## BOX: what the box reports

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| BOX-01 | What is the box's input P0.20 (note `0x60`)? Is it "external power present", and does the box start with every deck on thru when it is on, and off when it isn't? | External power [inferred, by analogy with the SL 2]; off on a box powered from USB alone [measured]; thru at power-up follows it [read] | `docs/SL4-COMMANDS.md`, "Hidi messages (`0x41`) and the thru switches", "Power-up and automatic thru"; `docs/SL4-COMMANDS.md`, "Note `0x60`, PHONO/CD, other notes", "Note `0x60` = input P0.20"; `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "note `0x60` (external power? audio power?)"; `plugin/SL4Status.h`, `note60`; `tools/sl4panel.m`, `print_status()`, "Note 0x60" | guided: "is the SL 4's power supply plugged in?"; `sl4panel`'s "Note 0x60" | `auto.status`, `guided.power`; the thru state at power-up isn't asked |
| BOX-02 | Does a deck's PHONO / CD switch send a report of a type the driver doesn't know? | No report of a known type follows a flip [measured]; one of a new type isn't ruled out: before 1.4.2 the driver dropped unknown types without a trace | `docs/SL4-COMMANDS.md`, "Note `0x60`, PHONO/CD, other notes", "No PHONO/CD report."; `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "Are the PHONO/CD switches really invisible to software"; `plugin/SL4Device.m`, `hid_read()`, `g_unknown_reports`; `tools/hwtest.sh`, `SWITCHES_REPORTED`, "doesn't report them to the computer" | guided: "flip Deck 1's PHONO / CD switch and back", while the kit watches; the driver's log line for a report of an unknown type. Only a driver of 1.4.2 or later logs one (once per type per connect): a tester on an earlier driver can't answer it, so the kit skips it and records the driver's version | `guided.phonocd`, with a driver of 1.4.2 or later |

## HID: the command protocol

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| HID-01 | Does the box play USB audio if reports are never enabled (`0x36` never sent)? | Yes [inferred]; the driver always sends it | `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "with `0x36` never sent"; `plugin/SL4Device.m`, `SL4_CMD_REPORTS` | none: a maintainer's test build that skips `0x36` | — |
| HID-02 | Is the `0x36` enable cleared when the box re-enumerates, so it must be sent after every connect? | Yes [read: FX2 bit `0x06`; the SL 3 does] | `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "Whether `0x36` is cleared on re-enumeration"; `plugin/SL4Device.m`, `SL4_CMD_REPORTS`; `plugin/SL4Device.m`, `request_state()`, "the enable at every connect" | none: a maintainer's test build. The driver sends it at every connect either way | — |
| HID-03 | How long does each command take, is the 150 ms wait enough, is there a 3–4 ms hold-off between commands for the box's main processor, and do rapid `0x41` bursts lose messages (its ring is 256 bytes)? | A few ms each [read: the FX2's hold-off]; the bursts [unknown] | `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "Timing: the FX2's ~3–4 ms holdoff"; `plugin/SL4Device.m`, `hid_cmd()`, "wait up to 150 ms for its reply"; `plugin/SL4Device.m`, `hid_cmd()`, "150 * NSEC_PER_MSEC" | none: a maintainer's timing run. Every kit run would show a timed-out command in the driver's log | — |

## FMT: the sample format

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| FMT-01 | Is capture 24 valid bits in bytes 1–3 of each 32-bit slot, with byte 0 always 0, on every box? | The layout [inferred: the descriptor and Rane's kext]; byte 0 is 0 [measured: one box, about 5.7 million samples] | `docs/SL4-COMMANDS.md`, "Sample format", "Therefore the 24 valid bits sit in bytes 1–3"; `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "Is the 32-bit container with 24 valid bits"; `docs/SL4-AUDIO-ENGINE.md`, "Still open", "Whether the capture pad byte is 0." | auto: every build counts the capture samples whose byte 0 isn't 0 and logs one line at a stream's stop if any; the kit reads the driver's log over its run | `auto.stream`, `auto.padbyte` |
| FMT-02 | Does the FX2 only move the FPGA's bytes, never touching a sample, and is the odd first capture packet (472 bytes, or an overrun) the FPGA's backed-up data? | Yes to both [inferred, as on the SL 3]; the driver discards each stream's first millisecond either way | `docs/SL4-COMMANDS.md`, "Endpoint setup in the FX2 (SET_INTERFACE, FX2 0x1349)", "the 8051 never touches sample data"; `docs/SL4-COMMANDS.md`, "Endpoint setup in the FX2 (SET_INTERFACE, FX2 0x1349)", "presumably the FPGA's data backed up" | none: the FPGA's bitstream isn't decoded | — |

## PORT: two computers

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| PORT-01 | Does each computer see a thru change made by the other (`0x40` to both), and does the last one win? | Yes [read: the box sends it to every enabled port] | `docs/SL4-COMMANDS.md`, "Hidi messages (`0x41`) and the thru switches", "computers see a thru change made by either"; `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "Are the `0x40` confirmations really delivered to both computers" | special (two computers): a thru change on one, `sl4panel` on the other | — (not in the kit) |
| PORT-02 | With a computer on each port, does one starting or stopping a stream switch the decks the other is playing through? | Yes [inferred: the box has one routing for both ports, and the driver routes the decks at stream start and stop] | `docs/SL4-AUDIO-ENGINE.md`, "Still open", "Port A, and two computers on ports A and B"; `docs/SL4-AUDIO-ENGINE.md`, entry 8 | special (two computers): play on one, start and stop on the other, watch the THRU lamps | — (not in the kit) |
| PORT-03 | Does the box report the other computer arriving (`0x49`) and leaving (`0x46`)? | Yes [read] | `docs/SL4-COMMANDS.md`, "Unsolicited reports (device → host)", `0x46`, `0x49`; `plugin/SL4Device.m`, `hid_read()`, `SL4_REPORT_OTHER_GONE`, `SL4_REPORT_OTHER_CAME`; `tools/sl4panel.m`, `print_status()`, "Other Port" | special (two computers): `sl4panel`'s "Other Port" as the other computer's cable goes in and out | — (not in the kit) |
| PORT-04 | What does Serato DJ Pro 2.5.5 send over the bridge (`0x42` → `0x43`), and does a two-computer setup work without both enabling reports? | Its port-status listeners are its two-computer logic [inferred]; the bridge payload [unknown] | `docs/SL4-COMMANDS.md`, "USB ports A and B (`0x45`, `0x46`, `0x49`)", "presumably its two-computer logic"; `docs/SL4-COMMANDS.md`, "Bridge packets (`0x42` → `0x43`)"; `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "Bridge packets: what Serato sends" | special (two computers, both with Serato DJ Pro 2.5.5) | — (not in the kit) |

## FW: firmware

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| FW-01 | Do boxes in the field run firmware other than 1.02? | 1.02 is the only firmware there is [read: Rane's last driver] | `docs/SL4-AUDIO-ENGINE.md`, "Still open", "A real firmware update"; `docs/SL4-COMMANDS.md`, "Commands", `0x01` | auto: `sl4panel`'s firmware version | `auto.status` |
| FW-02 | Does a real update with `sl4flash --update` work, and leave the box running? | Yes [inferred: the analysis of Rane's updater] | `docs/SL4-AUDIO-ENGINE.md`, "Still open", "A real firmware update"; `README.md`, "Intel Macs and firmware updates"; `README.md`, "Macs Intel y la actualización del firmware" | special (firmware update): the maintainers only | — (never in the kit) |
| FW-03 | In its updater, does the box enumerate as bcdDevice `0x9900` with the same four interfaces, and does `0x13` answer non-zero? | Yes [inferred: the boot program's FX2 image] | `docs/SL4-COMMANDS.md`, "Commands", `0x13`; `docs/SL4-COMMANDS.md`, "Boot device (bcdDevice 0x9900)", "The 0x9900 device is the ARM bootloader's own FX2 image"; `docs/SL4-COMMANDS.md`, "Protocol: every opcode on the update path", `0x13`; `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "whether `0x13` answers 1 in boot mode" | special (firmware update): seen while `sl4flash --update` runs | — (never in the kit) |
| FW-04 | Does the box answer the seven posted `0x14` blocks of each page (it should answer only the last)? | No reply to them [read] | `docs/SL4-COMMANDS.md`, "Commands", `0x14`; `docs/SL4-COMMANDS.md`, "Protocol: every opcode on the update path", `0x14`; `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "whether the box answers the seven posted `0x14` blocks" | special (firmware update) | — (never in the kit) |
| FW-05 | Does `sl4flash --leave-updater` (rewrite the table, then `0x16`) bring a box out of its updater without a full update? | Yes [inferred; untested] | `docs/SL4-COMMANDS.md`, "Safety classification", "If a tool enters boot mode only to inspect"; `AGENTS.md`, "Safety first", "the untested `--leave-updater`"; `tools/sl4dump.m`, `dump_updater()`, "`sl4flash --leave-updater` (untested)" | special (firmware update): only on a box already in its updater | — (never in the kit) |
| FW-06 | After power is lost mid-update, does the box stay in its updater at every power-up, and recover with `sl4flash --update`? Does a bad FPGA or FX2 section keep it there too? | Yes [inferred, high confidence: the per-section CRC check] | `docs/SL4-COMMANDS.md`, "0x17: enter boot mode (destructive) [read app L:0x9600–0x9724]", "on every power cycle"; `docs/SL4-COMMANDS.md`, "Interrupted update and recovery", "Every section is CRC-checked at every reset" | unsafe: it needs an interrupted update | — (never in the kit) |
| FW-07 | What is at flash `0x0000–0x0FFF`, does anything copy `0x5000` to `0x1000`, and is the chip an LPC2148? | A reset stub [inferred]; the copy [unknown]; the LPC2148 [inferred from its sector layout] | `docs/SL4-COMMANDS.md`, "CPU / flash map", "That is the 512 KiB **LPC2148** layout"; `docs/SL4-COMMANDS.md`, "CPU / flash map", "Reset stub that ends up at 0x1000"; `docs/SL4-COMMANDS.md`, "CPU / flash map", "Whether anything ever copies 0x5000 to 0x1000"; `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "flash `0x0000–0x0FFF`" | none: no command reads below `0x4000`; the chip's marking means opening the box, which isn't asked | — |
| FW-08 | Is the image header's version (offset `0x27`) unchecked, and is `0x15` unanswered by the running application? | Yes to both [inferred: Rane's updater and the application's dispatch] | `docs/SL4-COMMANDS.md`, "Image format", 0x27; `docs/SL4-COMMANDS.md`, "Safety classification", "Not implemented by the app, so useless here" | none: static analysis. The kit sends only the queries the driver itself sends | — |

## SERATO: Serato DJ Pro 2.5.5

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| SERATO-01 | Does Serato DJ Pro 2.5.5 reconnect at every SAMPLE RATE switch change, now the driver holds the restart 350 ms? | Yes, 4 of 4 [measured: one box]; why Serato needs it [inferred: a static reading of Serato, and its log] | `docs/SL4-AUDIO-ENGINE.md`, entry 14; `plugin/SL4Device.m`, `RATE_GAP_MS`, "dropout check sees IO stopped for over 200 ms" | guided: with Serato playing, "move the SAMPLE RATE switch, on the back of the SL 4, to the other side, and back"; "did Serato show its sample-rate message each time, and play on cleanly?"; the driver's "Stream start held" lines | `guided.serato` |

## SYS: the Mac

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| SYS-01 | Does the driver work on other Macs and macOS versions (12 and later), USB ports and hubs, than the one setup tested? | Yes [inferred] | `README.md`, "Tested on one SL 4"; `AGENTS.md`, "on its USB port B only" | auto: every kit run records the Mac, macOS, the link and hub depth with its results | `auto.mac`, `guided.tone`; every record has the configuration |
| SYS-02 | Does the driver work on an Intel Mac? | Yes [inferred: every binary has an Intel slice, built for macOS 12, the control panel app included] | `docs/SL4-AUDIO-ENGINE.md`, "Still open", "An Intel Mac"; `README.md`, "Intel Macs and firmware updates" | special (Intel Mac): the kit's whole run | the whole run; `auto.mac` records the processor |
| SYS-03 | Does Rane's own SL 4 control panel work with this driver on an Intel Mac? | Yes [inferred: SL4Api has its interface] | `docs/SL4-AUDIO-ENGINE.md`, "Still open", "An Intel Mac"; `AGENTS.md`, "Testing", "Rane's SL 4 control panel (Intel Macs only)" | special (Intel Mac): "open Rane's control panel: does it show the SL 4, and do its THRU switches work?" | `special.intel_panel` |
| SYS-04 | Does each macOS load the driver in a host process of its own ("Core Audio Driver (SL4Device.driver)")? | Yes on macOS 27 [measured]; older macOS [unknown] | `tools/latency/driver-host.sh`, its header comment, "a host process of its own" | auto: whether that process exists, with the macOS version | `auto.host` |
| SYS-05 | Does the installer show its title in the Mac's language (Spanish or English)? | Yes [inferred: Installer uses the lookup measured with `installer -pkginfo`] | `docs/LOCALISATION.md`, "1. The package's pages and title", "How Installer picks"; `Installer/package/resources/en.lproj/Localizable.strings`; `Installer/package/resources/es.lproj/Localizable.strings` | guided: "was the installer's window in your Mac's language?" | `guided.installer` |
| SYS-06 | Do the latency tools stop, saying so, when the SL 4 goes away or its rate changes? | Yes [inferred: not seen on an SL 4] | `tools/latency/README.md`, "Tools", "stop, saying so (exit status 3)"; `tools/latency/common.h`, `stop_if_device_changes()` | none: those tools are in the source, not the package; a maintainer's run | — |
| SYS-07 | Is a playback transaction list fatal only when 192 bytes or more lie before a page boundary? | [inferred: every build checked]; moot, as no list crosses a page now | `docs/SL4-AUDIO-ENGINE.md`, entry 11, "a list is fatal when 192 bytes or more" | none | — |

## Answered

Kept for their IDs and where the answer is recorded:

- USB-01: the socket printed USB A is port index 0, and the one printed USB B index 1
  (`docs/SL4-COMMANDS.md`, "USB ports A and B (`0x45`, `0x46`, `0x49`)", "USB A is index 0 and the one printed USB B index 1"; `docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "Which USB socket is port index 0").
- The SAMPLE RATE switch drives P0.29; `0x4A` answers it and `0x4B` reports a flip
  (`docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "the SAMPLE RATE switch on the back"; `docs/SL4-COMMANDS.md`, "Sample rates and how they are set", "P0.29 is a hardware input").
- Thru polarity, the deck notes and the aux channel without a thru (`docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "Thru polarity on the real box").
- The capture pad byte is 0 on one box (`docs/SL4-AUDIO-ENGINE.md`, "Still open", "Whether the capture pad byte is 0."); FMT-01 asks it of every box.
- The packet pattern, and a rate change mid-stream (`docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "The exact 48 kHz packet pattern").
- The box plays with no `0x37` (`docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "Does the box play USB audio with no `0x37` at all").
- No report of a known type follows a PHONO / CD flip (`docs/SL4-COMMANDS.md`, "Open questions only hardware can answer", "Are the PHONO/CD switches really invisible to software"); BOX-02 asks about
  unknown ones.

## Counts

| Area | Rows | auto | guided | special | unsafe | none |
|---|---|---|---|---|---|---|
| USB | 3 | 2 | 0 | 1 | 0 | 0 |
| BOX | 2 | 0 | 2 | 0 | 0 | 0 |
| HID | 3 | 0 | 0 | 0 | 0 | 3 |
| FMT | 2 | 1 | 0 | 0 | 0 | 1 |
| PORT | 4 | 0 | 0 | 4 | 0 | 0 |
| FW | 8 | 1 | 0 | 4 | 1 | 2 |
| SERATO | 1 | 0 | 1 | 0 | 0 | 0 |
| SYS | 7 | 2 | 1 | 2 | 0 | 2 |
| **All** | **30** | **6** | **4** | **11** | **1** | **8** |

A row is counted by the first way its answer column gives. USB-03 also has an optional special step, not in
the kit.
