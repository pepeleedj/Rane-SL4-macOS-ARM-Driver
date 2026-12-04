# SL 4 audio engine: low-latency streaming design, measurements and bug catalogue

This document describes how the SL 4 HAL plug-in (`plugin/SL4Device.m`) moves audio between CoreAudio and the
box, and how it handles the box coming and going and talking to clients (Serato, the control panel). The
driver is the SL 2 driver's engine (pepeleedj/Rane-SL2-Macos-ARM-Driver, `docs/SL2-AUDIO-ENGINE.md` there),
as the SL 3 driver is, with the SL 4's hardware in its place: the design, the reasoning and the SL 2's bug
catalogue apply as they stand, and this document gives the SL 4's differences and its own catalogue. The
SL 4's protocol is in `docs/SL4-COMMANDS.md`.

> **Tested on one SL 4** (firmware 1.02, its USB port B), at 48 and 96 kHz: "Results" below. The SL 4's
> other facts come from Rane's driver, API and firmware (static analysis, `docs/SL4-COMMANDS.md`); "Still
> open" at the end lists what is left to check on a box.

> **Fixing a playback or capture bug? Start here.**
> 1. Build and install a debug driver: `make install DEBUG=1`, and the test tools: `make latency`.
> 2. Connect a loopback cable from Deck 1 Out L to Deck 1 In L (channel 1), with deck 1's input switch on
>    LINE (`tools/latency/README.md`).
> 3. Run `tools/latency/restartcheck.sh` and `tools/latency/dptest.sh 60`. Both print PASS or FAIL.
> 4. Reproduce stalls and errors on demand with `tools/latency/bin/sl4dbg` (stall the USB queue, error capture
>    packets), and read the driver's log with `tools/latency/logq.sh`.
> 5. The SL 2's [bug catalogue](#bug-catalogue) gives each past bug's symptom and regression test for the
>    shared engine; the SL 4's own entries are below.

## Results

An SL 4 with firmware 1.02, on its USB port B (port A was not tested), connected directly to an
Apple Silicon Mac, with the 1.4.0 debug driver (2026-12-02). Loopback on Deck 1 (channel 1) at 48 kHz
and on Aux (channel 9) at 96 kHz:

- `make hwtest ARGS="--loopback"` passes at both rates: status, SL4Api in both slices, the rate
  following the box, thru on decks 1–4, the safety offset, restarts, the glitch tests (30 s with no
  heartbeat; idle and with every core busy), IO buffer sizes, volume and mute, meters, the early read
  under a 20 ms stall, and both fault hooks. Its steps at the box pass too: the SAMPLE RATE switch
  both ways, the Mac sleeping and waking, and unplugging and replugging while idle and mid-stream.
- **Round trip** (DVS estimate, `rtlat`): at 48 kHz 7.5 ms at a 32-frame IO buffer, 8.9 ms at 64,
  11.5 ms at 128, 27.5 ms at 512; at 96 kHz 6.5, 7.2, 8.5 and 16.5 ms. The latency the timestamps don't
  account for is 130 frames at 48 kHz and 225 at 96 kHz, at every buffer size (§4).
- **Capture packets**: 6 frames per microframe at 48 kHz and 12 at 96 kHz, with about one in 1200
  samples moving a frame between neighbouring packets (5/7, 11/13). The box's clock ran 11–30 ppm slow
  of nominal against the Mac's.
- **Channel order, thru, the rate switch**: as `docs/SL4-COMMANDS.md` gives them, each checked.
- A rate change mid-stream: the stream stops and restarts at the new rate within about 180 ms.
- **Stale and odd capture packets at stream start** (entry 9, fixed): every stream began with the end of
  the previous stream's audio (5–12 frames of a tone after a stream that played one), and about 1 in 20
  with an odd-length or overrun packet in its first 0.25 ms, which moved the timeline 5–14 frames until
  the clock tracking brought it back within about 2 s (`rtlat` missed clicks in such streams). With the
  first transfer discarded, at 48 and 96 kHz: no stale audio in any stream (`startcheck`, 10 of 10 at
  each rate), odd packets only in the discarded transfer, sent − captured within 1–2 frames in 81 of 81
  streams, the same latency (130 and 225 frames), and `make hwtest ARGS="--loopback"` passing at both.
- **Transaction lists that crossed a memory page** (entry 11, fixed): with every list in its own aligned
  256-byte block, `make hwtest ARGS="--loopback --no-physical"` passes at 48 and 96 kHz on the debug
  build (19 of 19 run) and on the release package (13 of 13 run). `check-txlists` passes on the installed
  driver. The steps at the box weren't repeated, as the fix moves only where the lists sit in memory.

## What differs from the SL 2

| | SL 2 | SL 4 | Where |
|---|---|---|---|
| USB | `1CC5:0013`, one FX2 with an FPGA | `1CC5:000F`, an ARM7 (LPC2148-class) main processor with an FPGA and **two FX2s, one per USB port** (A and B, for two computers) | `docs/SL4-COMMANDS.md` "Hardware" |
| Channels | 4 in / 4 out, 16-byte frames, 112-byte packets | **10 in / 10 out**, 40-byte frames, **520-byte packets** (13 frames: 96 kHz) | `NCH`, `FRAME_BYTES`, `PKT_MAX` |
| Sample rate | 44.1 or 48 kHz, set by the host (`0x31`) | **48 or 96 kHz, chosen on the box** (its input P0.29); no command sets it. Read with `0x4A`, reported when it changes with `0x4B` | §5 |
| Thru | 2 decks, notes `0x5C`/`0x5D` | **4 decks**, notes `0x5C`–`0x5F`; the fifth stereo pair (Aux) has no thru | `set_thru` |
| Input switch | LINE/PHONO, one switch, reported as note `0x61` | PHONO/CD, one per deck, not reported at all (not visible to software) | — |
| Firmware | FX2 + FPGA in an I2C EEPROM; USB bootloader at bcdDevice `0x0000`; RAM-loaded bootstrap | ARM flash behind a protected **firmware updater**, which enumerates as bcdDevice **`0x9900`** | §6, `tools/firmware/` |
| Reports | `0x40` Hidi | `0x40` Hidi, `0x43` bridge packet, `0x46`/`0x49` the other port's computer left/came, `0x4B` rate change; `0x36 [5]` must be exactly 1 | §7 |
| Serial | the USB serial string | the same constant `"RH.01.00"` on every SL 4 | — |

## Design

The engine (timeline clock, capture with the early read, deep-scheduled playback with late writes, output
volume, teardown on the USB queue, stream generations, hot-plug, the client properties) is the SL 2's,
unchanged except where listed here. Read `docs/SL2-AUDIO-ENGINE.md` §1–§8 there for how it works and why.

### 1. Timeline clock (`clk_*`)

As the SL 2's. The box's packets carry 5–7 frames per microframe at 48 kHz and 11–13 at 96 kHz (Rane's kext
accepts exactly those); the clock tracks the box's real count from capture either way.

### 2. Capture

As the SL 2's, the early read included: every capture buffer is filled with `0xFF` (`CAP_MARK`) before it
is queued, and a frame has arrived once the pad bytes of its first and last samples read 0. The SL 4
writes every pad byte as 0, as the SL 2 does [measured: "Still open" item 1]. The ring is 131072 frames
(1.36 s at 96 kHz).

**A stream's first capture transfer (1 ms) is discarded.** When capture starts (alternate setting 1),
the box's FX2 sends two packets of its buffer's stale contents first (240 bytes each at 48 kHz, 480 at
96 kHz; `docs/SL4-COMMANDS.md`, "Endpoint setup"): the end of the previous stream's audio, which clients
heard as 0.25 ms of it again at the start of the next stream. In about 1 stream in 20, a packet of an odd
length (e.g. 472 bytes) or one longer than the transfer asked for (`kIOReturnOverrun`) follows within the
same millisecond. The timeline is placed on the first live packet after that, by its bus time, so the
latency is unchanged. Throughout a stream, a packet that isn't whole frames within one of the nominal 6
(or 12) is treated as errored and filled with silence at the nominal size (`cap_bytes_live`), the window
Rane's kext keeps to (5–7 or 11–13 frames); the early reader leaves such a packet to the completion. Entry
9 below.

### 3. Playback: deep schedule with late writes (`dp_*`)

As the SL 2's. Packet sizes are predicted from the box's clock and steered to match capture, as the
box's playback endpoint is asynchronous with implicit feedback from capture (the same arrangement as the
SL 2's); `PKT_MAX` (520 bytes) bounds them at either rate.

### 4. Reported properties

As the SL 2's: input safety offset 1.5 ms (`'sl4i'`), output safety 2.0 ms, output latency 1.5 ms, 32
frames of input device latency. The output stream's latency is 0.6 ms (the SL 2's is 32 frames): the
round trip the HAL's timestamps don't account for, measured with `rtlat` on an SL 4 (firmware 1.02), is
130 frames at 48 kHz and 225 at 96 kHz, part fixed in time rather than in frames, and the reported total
is 133 and 234, slightly over at both rates (entry 7 below). Change them only to measured values.

### 4a. Output volume (`vol_*`)

Master and mute, and one volume per output channel: elements 1–10, named Deck 1–4 and Aux (the
channel order, confirmed on a box).

### 5. Sample-rate changes

The SL 4 chooses its rate itself, 48 or 96 kHz, from the SAMPLE RATE switch on its back panel (an input on
its main processor, P0.29), and the host cannot set it: `0x30`/`0x31` don't exist (`0xFF`), and the USB
Audio Class sampling-frequency SET is STALLed (`docs/SL4-COMMANDS.md`, FX2 0x1AD6). So the device publishes
**only the box's rate** (one nominal rate, one format), as Rane's kext does:

- At connect, `refresh_hw_status` reads it with `0x4A` and `rate_follow` takes it. The device is not in the
  HAL's list yet at that point (it is published after the box is opened), so the rate is simply set; the
  HAL reads it when it sets the device up.
- When the box changes its rate it sends `0x4B` (with reports enabled) and switches its clock once the
  FX2 on each active port has passed it on. `hid_read` hands it to `rate_follow`, which asks the HAL for a
  configuration change to the new rate (off the USB queue: the HAL may call back at once). The HAL stops
  IO, `SL4_PerformDeviceConfigurationChange` switches the rate and the timeline (restarting any stream
  still running), and the HAL starts IO again. That start waits until 350 ms after the stream stopped
  (`RATE_GAP_MS`), so Serato DJ Pro 2.5.5 sees the pause and reconnects at the new rate (bug catalogue
  entry 14). The first packets at the new size can reach the driver before the device has switched; they
  are a few milliseconds of wrong-rate audio before the restart.
- The settle check (§6) reads `0x4A` again 2 s after connecting and after a wake, in case a `0x4B` was
  missed.
- A client asking for another rate (Audio MIDI Setup, an app's format) is refused, and the log says the
  rate is set on the box.
- The last rate seen is kept in the plug-in's storage, so after a restart of coreaudiod the device comes up
  at it (48 kHz until a box has been read).

### 6. Connect, disconnect and status

As the SL 2's, with:

- **Boot mode**: a box in its firmware updater enumerates with bcdDevice `0x9900` (Rane's kext tells it
  apart the same way). The driver never opens it, so `sl4flash` can, and lists the device with
  `boot_mode` set so clients can say the box needs its firmware. There is no RAM-loaded bootstrap to
  detect by version (c.f. the SL 2's 1.02 and the SL 3's 2.25).
- **At connect**: first, as soon as the HID pipes are open, every deck on thru (or as before a replug
  mid-stream): a box that has just powered up passes thru until then. Then the firmware version (`0x01`),
  USB link (`0x0a`), the serial string, the port status (`0x45`: which of the box's ports this Mac is on,
  and whether a computer is on the other one), reports enabled (`0x36`, exactly 1) and a state dump
  (`F0 17 04 F7`: the four decks' thru and note `0x60`), and the rate (`0x4A`).
- **The settle check** (2 s after connecting, 4 s after a wake): with nothing streaming, the decks'
  routing from a state dump is put back if the box lost it (the box itself forces every deck to thru
  while its input P0.20 is high and no USB port is active); the rate as above.
- **The routing across a replug mid-stream** is kept for all four decks, as on the SL 2 (entry 53 there).
- **Thru at stream stop** waits 1 s (`STOP_WAIT_MS`), and a stream starting within it cancels it, as a
  replug mid-stream waits 5 s for the stream to restart (`RESUME_WAIT_MS`): entry 12.
- **Two computers**: each of the box's USB ports is a separate USB device, both `1CC5:000F` with the same
  serial. The driver opens the first one it finds; a Mac connected to both ports gets one SL 4 device.
  The other computer's coming and going reaches clients as `0x46`/`0x49` reports and updates `port_b`
  in the status.

### 7. The HID path for clients (`sl4h`, `sl4s`, `sl4q`, `sl4m`, `sl4i`)

As the SL 2's: `'sl4h'` passes any command to the box and gives the reply back to the process that sent
it (refusals `0xFF`, `0xFE` and `0xFD` included); `'sl4q'` gives every client process the box's
unsolicited reports (`0x40`, `0x43`, `0x46`, `0x49`, `0x4B`), unchanged; `'sl4s'` is `SL4StatusPacket`
(`plugin/SL4Status.h`: the SL 2's layout, then the box's rate and note `0x60`); `'sl4m'` is 20 peak
levels (inputs 1–10, outputs 1–10). The driver adds no reports of its own (c.f. the SL 2's `0x4F` rate
event: the SL 4's own `0x4B` serves).

### 8. SL4Api (`tools/SL4Api.m`)

A replacement for Rane's `SL4Api.framework` 2.0.1f1 (Rane's "Sixty-Eight" API), on top of §7, with the same
exports, signatures and return codes. Serato DJ Pro 2.5.5 uses ten of them (`docs/SL4-COMMANDS.md`, "What
Serato DJ Pro 2.5.5 uses"); `tools/sl4apitest.c` checks them as Serato calls them.

## Platform facts worth knowing

As the SL 2's (`docs/SL2-AUDIO-ENGINE.md` there).

## Bug catalogue

Each entry: symptom → cause → fix → how to test for it again → commit. Tests marked *(debug)* need a debug
build; *(hook)* uses `tools/latency/bin/sl4dbg`.

**The shared engine.** The SL 2 driver's catalogue (`docs/SL2-AUDIO-ENGINE.md` there) covers the engine
this driver shares: the timeline, capture, the deep schedule, teardown, connect and status handling, the
passthrough, the early read, the rate kept across restarts, the settle check, the routing across a replug,
and the interfaces kept from other drivers. All of it came to the SL 4 in the commit that rebuilt the
driver on that engine; each of its regression tests applies here, with channel 1 for the loopback. Its
"Porting to the SL 3 / SL 4" table lists which entries needed checking against the SL 4: they are the
entries below.

**Before that commit** the SL 4 driver (a port of an earlier SL 3 driver, written without the SL 4's own
firmware or Rane's SL 4 binaries) had, among the SL 2 catalogue's bugs, the following SL 4-specific ones.

### SL 4

1. **No audio at 96 kHz, and broken audio at 48 kHz whenever the box sends 7-frame packets near its limit.**
   - Cause: packet buffers of 280 bytes (7 frames of 40); the SL 4's endpoints are 520 bytes (13 frames, for
     96 kHz).
   - Fix: `PKT_MAX` 520, from the descriptors.
   - Test: `make hwtest ARGS="--loopback"` at 48 and at 96 kHz (flip the box's SAMPLE RATE switch between runs).
   - In the commit that rebuilt the driver.
2. **The device offered 44.1 kHz and set the rate with `0x31`; the box ignored both.**
   - Cause: the SL 2's rate handling. The SL 4 has no 44.1 kHz and no rate command (`0xFF`): the box chooses
     48 or 96 kHz itself. A device at 44.1 kHz (or at 48 kHz with the box at 96) plays at the wrong speed.
   - Fix: the device follows the box (§5): `0x4A` at connect and in the settle check, `0x4B` when it changes;
     only the box's rate is offered.
   - Test: `sl4panel` shows Device rate = Box rate; Audio MIDI Setup lists one rate; flip the box's rate
     with a stream running and the stream continues at the new rate.
   - In the commit that rebuilt the driver.
3. **Firmware version and serial always unknown.**
   - Cause: commands `0x10` (version) and `0x04` (serial) from other Rane boxes: the SL 4 answers `0xFF`.
   - Fix: `0x01` for the version, as Rane's SL4Api; the serial from the USB string (the same on every SL 4).
   - Test: `sl4panel` shows Firmware 1.02.
   - In the commit that rebuilt the driver.
4. **A `0x37` heartbeat, thought to be needed for USB audio.**
   - Cause: carried over from the SL 3 driver's earlier belief. On the SL 4 the FX2 answers `0x37` by itself
     and touches nothing else; Rane's kext never sends it.
   - Fix: no heartbeat, as on the SL 2 (its entry 29) and SL 3.
   - Test: `make hwtest ARGS="--loopback"`: the glitch test runs with no heartbeat.
   - In the commit that rebuilt the driver.
5. **A box in its firmware updater would have been streamed from.**
   - Cause: no boot-mode check; the updater enumerates with the same IDs (bcdDevice `0x9900`).
   - Fix: only bcdDevice `0x0100` is opened; `0x9900` sets boot mode (§6).
   - Test: `sl4flash --update` (with a box): while it runs, `sl4panel` reports boot mode and the driver's log says
     the box is in its firmware updater.
   - In the commit that rebuilt the driver.
6. **A second unplug before the stream restarted could put every deck on thru at the next replug.**
   - Cause: a replug's fallback (thru after 5 s with no stream) still fired when the box was unplugged again
     before it was due: it cleared the remembered routing with the box away.
   - Fix: every unplug moves the fallbacks' window on, so a waiting one does nothing; the next replug
     restores the routing and waits again. From the SL 2 (its entry 59, `c69b7db` there, found by its
     hardware test).
   - Test: unplug mid-stream, replug, unplug again within 5 s, replug within 30 s of the first unplug:
     "Decks routed as before the unplug" after each replug, and one "No stream restarted" line, 5 s after
     the last.
7. **At 96 kHz the reported latency was 17 frames (0.18 ms) short of the real round trip.**
   - Cause: the SL 2's figures, 32 frames of input device latency and 32 on the output stream, fixed in
     frames. Measured on an SL 4, the latency the HAL's timestamps don't account for is 130 frames at
     48 kHz (reported 136) and 225 at 96 kHz (reported 208): part of the box's share is fixed in time, so
     at 96 kHz the frame counts fall short, and a client lining up input with output is off by that much.
   - Fix: the output stream's latency is 0.6 ms (`OUT_STREAM_LATENCY_MS`), so the total is 133 and 234
     frames, slightly over at both rates.
   - Test: `tools/latency/bin/rtlat "SL 4" 1 1 8 128` at each rate: the hidden latency (130 frames at
     48 kHz, 225 at 96 kHz) at or a little under the reported total: the output's device latency
     (`devprobe`'s "Latency (out)") plus 32 frames plus 0.6 ms.
   - Found with `rtlat` in the first hardware session. Commit `5ba8099`.
8. *Withdrawn before release:* leaving the decks' routing to the clients while a computer is on the box's
   other USB port came out of 1.4.0 untested; "Still open" item 2 says what it needs.
9. **Every stream began with the end of the previous stream's audio, and about 1 in 20 with its input
   and output 5–14 frames apart for 2 s.**
   - Cause: selecting capture's alternate setting 1 makes the box's FX2 reset its endpoint and commit
     two IN packets of its buffer's stale contents (FX2 0x140C–0x1475), the previous stream's last
     12 frames (24 at 96 kHz). The driver selects it at every stream start, so every stream got them;
     Rane's kext selects it once, when it loads. Sometimes a packet of backed-up data follows in the
     same millisecond, of an odd length (472 bytes, 11.8 frames) or longer than the 520 bytes asked for
     (`kIOReturnOverrun`): the driver counted its whole frames as audio, and could place the timeline on
     it.
   - Fix: the stream's first capture transfer is discarded, and the timeline placed on the next live
     packet by its bus time (the latency is unchanged: 130 frames at 48 kHz before and after). A packet
     that isn't whole frames within one of the nominal count is treated as errored, in the completion
     and in the early read (`cap_bytes_live`), as Rane's kext ignores packets outside 5–7 or 11–13 frames.
   - Found by logging each odd packet's position in the stream (debug build), then playing a tone and
     starting a silent stream: 5–12 frames of the tone in 6 of 6.
   - Test: `tools/latency/bin/startcheck "SL 4" <ch> 10` with the loopback cable (in `make hwtest
     ARGS="--loopback"`): "0 of 10". Debug build: the "odd capture packet" log lines say "discarded at
     stream start", and every stream's `DBG dp result` has sent − captured max 1 or 2 frames.
   - Commit `99fc554` (the test, `startcheck`: `25d5e5d`).
10. **The SL 4 shared the SL 2's clock domain, so the HAL took the two boxes' clocks as one.**
   - Cause: `kAudioDevicePropertyClockDomain` returned `'RAN2'` (`0x52414E32`), the SL 2 driver's value,
     carried over with its engine. Devices in the same non-zero clock domain are declared to run from
     one clock, so with an SL 2 and an SL 4 on one Mac, an aggregate device of the two could leave out
     the drift correction their separate clocks need.
   - Fix: `'RAN4'` (`0x52414E34`), as the SL 3 uses `'RAN3'`. The driver publishes one SL 4 device
     whichever of the box's ports it is on, so one value is enough.
   - Found by the SL 3 driver's audit of the three drivers' shared code (read).
   - Test: the device's `kAudioDevicePropertyClockDomain`, read through the HAL, is `0x52414E34`,
     different from the SL 2's and the SL 3's (`devprobe` doesn't print it).
   - Commit `3bce310`.
11. **A transaction list that crossed a memory page could panic the Mac.**
   - Symptom: a kernel panic in Apple's XHCI driver (`AppleUSBXHCIIsochronousRequest::update`, a write
     fault). It came a few seconds into a stream, three times in three runs, on macOS 27.0.1, with an
     SL 2 driver built from this engine.
   - Cause: the playback schedule's transaction lists (8 × 28 = 224 bytes each) were one static array,
     whose position the build fixes.
     - In that build, one list started 0x3f30 into a 16 KiB page, so its last transaction ran onto the
       next page. The kernel faulted writing that transaction's `timeStamp`, at the first bytes of the
       next page [read: the panic reports against the kernelcache, and `nm`].
     - Lists that cross a page with less of the list before the boundary haven't panicked. One rule fits
       every build checked: a list is fatal when 192 bytes or more lie before the boundary [inferred].
     - Any change to the code or data moves the lists, so any build can land on the fatal side. The
       SL 4's 1.4.0 build had two lists crossing a page, though not on the fatal side.
     - The capture lists were `calloc`'ed, so their placement varied from run to run.
   - Fix: every transaction list, playback and capture, is a `TxList`: one 256-byte block, aligned to
     256. 256 divides every page size, so no list crosses one.
   - Found from the panic reports: the process lists showed an SL 2 stream starting at each panic. The
     faulting address then matched that driver's list layout to the byte.
   - Test: `make plugin` runs `tools/check-txlists.sh` (`nm`: `g_dp_tx` and `g_cap_tx` aligned to 256
     bytes in every slice), and `make hwtest` runs it on the installed driver before any stream.
   - Commit `80262d7`.
12. **After a replug mid-stream, or at a client's launch, the decks passed thru for a few hundred ms.**
   - Symptom: an audible burst of the turntables' timecode at the mixer, with Serato DJ Pro 2.5.5: after a
     replug mid-stream (the THRU lamps flashing), and at every launch.
   - Cause, two parts:
     - Serato DJ Pro 2.5.5 stops and restarts its stream at launch and around a reconnect. The driver put
       the decks on thru as soon as the last stream stopped, so each of those stops passed thru until the
       restart: 131 ms after a replug, 320 ms at a launch, 194 ms around a rate flip [measured: driver
       log, 2026-12-03].
     - A box that has just powered up passes thru until the host routes it [measured: the THRU lamps
       flash on at a replug; read: the box forces thru while its input P0.20 is high and no USB port is
       active]. The driver routed it only after its status queries: 72 ms after it appeared, or 272 ms
       when the first open was refused [measured].
   - Fix: thru at a stop waits 1 s (`STOP_WAIT_MS`, `thru_restore_later`), and a stream starting or an
     unplug cancels it. At connect the routing goes as soon as the HID pipes are open, before the status
     queries (`usb_open_hid`). The time before the box enumerates can't be shortened from the Mac.
   - Found: a booth test of 1.4.0 with Serato DJ Pro 2.5.5, and the driver log.
   - Test: `make hwtest`, "thru held across a stream restart" (two streams back to back: no thru read in
     between, and one restore logged, after the second). After a replug mid-stream, the driver logs how
     long the routing took ("routed N ms after the box appeared").
   - Commits `0bcaa86` (the stop wait), `ea099a8` (routing at connect), `638836d` (the test).
13. **Data from a client that wasn't audio played as a full-scale buzz.**
   - Symptom: with Serato DJ Pro 2.5.5 running and nothing playing, a SAMPLE RATE change 96 → 48 kHz
     could leave a continuous harsh buzz on the outputs until the switch went back or Serato was quit.
   - Cause: Serato wrote values around 1e34 into outputs 1-6 (the driver's output meters, which show the
     clients' mix, read about +680 dB) [measured, 2026-12-03]. The driver clipped every sample to
     [-1, 1], so the garbage went out at full scale. NaN wasn't caught either: its conversion to an
     integer is undefined in C.
   - Fix: in ProcessMix, a channel whose samples in that IO buffer include one that isn't finite or is
     beyond +24 dBFS (`MIX_MAX_AUDIO` 16) is silenced for the buffer, before the volume and the meters
     (`mix_mute_non_audio`, `plugin/SL4Mix.h`). The whole channel, as the garbage's smaller values would
     still crackle. Overs up to 16 clip as before, and the conversion maps NaN to 0 (`mix_to_s32`). Every
     build logs one line at stream stop if anything was muted.
   - Found: a booth test of 1.4.0, with the meters read while it buzzed; a test client holding its
     stream across the same changes and writing silence got clean output.
   - Test: `make mixtest` (`tools/test-mix.c`), on the Mac with no box. It fails on a copy without the
     limit or the NaN case.
   - Commit `625c48e`.
14. **Serato DJ Pro 2.5.5 followed only some SAMPLE RATE changes.**
   - Symptom: after about 3 changes in 4, Serato carried on at the old rate (and wrote the data of
     entry 13); after the rest it reconnected and showed its sample-rate message.
   - Cause: Serato DJ Pro 2.5.5 doesn't follow the device's rate by itself. It reconnects only when its
     dropout check finds IO stopped for over 200 ms, looking every 100 ms once its stream has run 4 s
     [inferred: a static reading of its binary, and its log: 52 changes, 11 reconnects]. The HAL's stop,
     rate change and start leave about 0.25 s without IO [measured: driver log], so a check landed in
     that window only sometimes.
   - Fix: the first StartIO after a rate change waits until 350 ms after the stream stopped
     (`RATE_GAP_MS`, `rate_gap_wait`), so IO stops for about 0.4 s. The decks stay off thru (`STOP_WAIT_MS`
     is 1 s). The log says how long the start was held.
   - Found: Serato's log next to the driver's.
   - Test: Serato DJ Pro 2.5.5 at the box: each change shows its message, with no buzz.
   - Commit `a00e988`.

## Testing

As the SL 2's (`docs/SL2-AUDIO-ENGINE.md` there, "Testing"), with `tools/hwtest.sh` for the SL 4: the
loopback on channel 1, the rate tests at whatever rate the box is set to (and, as a physical step, after
flipping it), thru on decks 1–4, and the port status.

In a test with Serato DJ Pro 2.5.5, name each channel by the SL 4's own deck number (Deck 1–4, Aux) and
the mixer channel it feeds by its position and label (for example, "the leftmost channel"), never by a
Serato deck number alone. Serato's 4-deck numbering is a user setting (1-2 the left pair, or 1-2 the
centre pair), so record the setting with the results.

## Still open

Every open question, with how a test run answers it, is in `docs/OPEN-QUESTIONS.md`.

Checked in the first session with a box ("Results"): streaming at both rates, the channel order, thru
polarity and deck order, the early read, latency, the rate switch (idle and mid-stream), sleep and
replugs, `sl4dump` and `sl4flash --check`. Serato DJ Pro 2.5.5's timecode control (ABS, REL and THRU)
was checked later, at 48 and 96 kHz. Left to check on a box:

1. **Whether the capture pad byte is 0.** **Answered:** yes.
   - [measured] Debug build, a tone on the loopback, firmware 1.02, port B through 2 USB hubs,
     2026-12-03: 0 non-zero in 1,910,860 samples at 48 kHz and in 3,822,670 at 96 kHz.
   - [read] The firmware can't show it. The SL 4's image has no DSP section, so the FPGA packs the AK4556
     codecs' samples, and its bitstream isn't decoded.
   - The early read relies on it (§2), and hwtest checks it in the debug build ("capture pad byte is 0").
     Every build counts the pad bytes that aren't 0, and at stream stop logs one error line if any
     weren't: "capture: assumption broken: N of M samples had a non-zero pad byte (the early read relies
     on it)".
2. **Port A, and two computers on ports A and B**: the port status, `0x46`/`0x49`, Serato's bridge
   packets, and the decks' routing. The box has one routing for both ports, and the driver routes the
   decks by itself (USB audio at stream start, thru at stream stop and at connect), so with a computer
   on each port, one starting or stopping switches the decks the other is playing through. The fix
   needs to track which computer set the routing: route at stream start and stop unless the other
   computer changed it since (a `0x40` thru report the driver didn't cause), hand it back when that
   computer leaves (`0x46` with nothing streaming here), re-read the port status (`0x45`) in the settle
   check, and test it with two computers. One Mac cabled to both of the box's ports needn't be
   designed for.
3. **A real firmware update** with `sl4flash` (the box should stay recoverable over USB, per the
   analysis of Rane's code). With 1.02 the only firmware there is, it would only rewrite what is there.
4. **An Intel Mac**, and Rane's own SL 4 control panel there.
