# Latency and glitch test tools

These tools measure what a DJ feels: the round trip from a deck input, through the computer, back out to
the deck output, and whether that audio ever breaks up. They come from the SL 2 driver, where they took
the estimated DVS round trip from ~105 ms to 12.2 ms measured at a 128-frame IO buffer and 9.3 ms at a
64-frame one, with no glitches under load. The SL 4 driver shares that engine; on an SL 4 it measures 8.9 ms
at a 64-frame buffer at 48 kHz and 7.2 ms at 96 kHz (see "Expected results"). See `docs/SL4-AUDIO-ENGINE.md`.

The measurement tools work with any CoreAudio device. `dptest.sh`, `restartcheck.sh` and `logq.sh` take
the device name, the driver's log subsystem and the looped-back channel from environment variables, and
`restartcheck.sh` the driver's bundle too (the other tools take the device name and channels as
arguments):

```
SL_DEVICE="SL 4" SL_LOG_SUBSYSTEM=com.rane.sl4 SL_LOOP_CH=1 SL_DRIVER_BUNDLE=SL4Device.driver tools/latency/restartcheck.sh
```

The log lines the scripts look for are the SL 4 driver's (the same as the SL 2 driver's), so they need
adapting for another driver.

## The SL 4's sample rate and channels

- **The rate is chosen on the box**, 48 or 96 kHz, with the SAMPLE RATE switch on its back; the driver publishes whatever
  rate the box is at and refuses any other. So the tools can't switch rates: `setrate` only shows the
  rate, and the tests run at the rate the box is at. To test the other rate, flip the box's 48/96 kHz
  control and run them again (`ratetest.sh <device> <seconds>` and `make hwtest` can watch for the
  change while someone flips it).
- **The channels**: 1-2, 3-4, 5-6 and 7-8 are decks 1-4 (left, right) and 9-10 Aux, in and out
  (checked on a box with a loopback cable on each jack). The tests default to channel 1 (Deck 1 Out L →
  Deck 1 In L); for another, set `SL_LOOP_CH` for the scripts and `make hwtest`. Aux (`SL_LOOP_CH=9`)
  has no thru.

## Setup

1. Build the tools: `make latency` (into `tools/latency/bin/`).
2. Connect a **loopback cable** from Deck 1 Out L to Deck 1 In L: channel 1. Use nothing else on that
   output: the tools send clicks and a loud tone into it.
3. Set Deck 1's PHONO/CD switch, on the front of the SL 4, to **CD**. A line-level signal into the phono
   preamp clips, and the glitch test then reports a glitch at its first analysed sample. The SL 4 does
   not report its PHONO/CD switches, so no tool can check this: look at the switch. (Aux has no such
   switch: a loopback on Aux, `SL_LOOP_CH=9`, needs nothing set.)

   The cable can stay in after the tests. With nothing streaming the decks are on analogue thru, which
   makes a loop through a cable on a deck; that is harmless.
4. Install the driver build under test: `make install` (add `DEBUG=1` for the driver's counters and
   `sl4dbg`), which builds it and runs `sudo tools/install-sl4.sh`. The script replaces the binary inside
   the installed driver, so the release package (`Installer/RaneSL4-macOS-Universal.pkg`) must be
   installed first. Run the script directly for its other options: `--api` also installs a built SL4Api
   (`make api`), saving the previous one; `--restore-api` puts that back.

## Running everything

`make hwtest` runs the SL 4's hardware tests in one go (`tools/hwtest.sh`) and ends with a PASS / FAIL /
SKIP summary; the full output goes to a log file it names. It runs them in the order that needs the
fewest physical steps:

1. with only the box attached: the driver's status (including the box's USB port and that it is not in
   its firmware updater), SL4Api as Serato DJ Pro 2.5.5 calls it (`sl4apitest`, both slices), the
   device's rate being the box's and a host rate change being refused, the input safety offset setting,
   and the early capture read working;
2. with `ARGS="--loopback"`, which says the loopback cable is in (the tests play clicks and a loud tone
   into Deck 1 Out L): `restartcheck.sh`, `startcheck` (no stale audio at stream start), `sl4panel
   stream` as the community test kit runs it (its quiet tone's peak on the looped-back input), a 30 s glitch
   test (with no 0x37 heartbeat sent), IO buffer sizes, the output volume and mute (it puts your volume
   and mute back afterwards), the level meters, and with a debug build `dptest.sh`, the capture packet
   sizes and the `sl4dbg` fault hooks (a USB stall, errored capture packets), all at the box's rate;
3. steps for someone at the box: the SAMPLE RATE switch, on the back of the SL 4 (the device must follow
   it, both ways), sleeping and waking the Mac, unplugging and replugging while idle and while a
   (silent) stream runs, and Deck 2's PHONO / CD switch to PHONO and back (seen on Deck 2's input, while a
   silent stream keeps the deck off thru, or Enter when done). They all come last, and the loopback cable can stay in. There is no separate
   gate: the first step, the SAMPLE RATE switch, waits up to `HWTEST_GATE_WAIT` (default 900 s) for
   someone to walk to the box, and if nobody flips it, every step at the box is skipped. Each later step
   waits up to `HWTEST_WAIT` (default 300 s) until it sees the change, so nothing needs typing. A step
   nobody does is reported as SKIP with the reason, not as a failure; the unplug and replug are seen in
   the USB registry, so only what the driver does with them can fail. `ARGS="--no-physical"` skips the
   steps at the box.
   Each instruction is two lines: the instruction first, `>>> <text>`, then
   `    (waits up to <n> s for the change; <id>)`. It's the format the SL and Sixty test scripts share, so a
   watcher can grep for `>>>`. Instructions name the box's switch and sockets by the text printed on it
   (SAMPLE RATE, AUX, USB B). The summary at the end gives the counts, each failure with its reason, what
   wasn't tested and why, and the test configuration (box, firmware, rate, port, link, hubs, build,
   macOS).
4. last, any report from the box of a type the driver doesn't know, during the PHONO / CD flip and over
   the whole run (`docs/OPEN-QUESTIONS.md`, BOX-02). It answers a question, so it doesn't fail: PASS with
   the flip seen, SKIP without it.

`make validate` (`tools/validate.sh`) runs hwtest as part of a whole validation pass in one window: the
debug build and the release package installed in turn, the driver's log captured, and one summary.

Run it in a Terminal window, so the steps show as they come up. A release build skips the tests that
need the debug build's counters and hooks; run it again with a debug build to cover those. To cover both
rates, run the loopback tests once at each: flip the box's rate control between the runs.

## Tools

Each tool takes the device, its channels and its rate once, at the start. `rtlat`, `sinetest`, `startcheck`,
`meters`, `chtone` and `chrec` stop, saying so (exit status 3), if the device goes away (the SL 4 unplugged,
the driver reloaded) or its rate changes while they run, rather than report what they measured after it:
run the tool again. This is built but [inferred]: it hasn't been seen on an SL 4.

They also report as they go: their output is line-buffered, so a pipe gets each line as it's printed;
`sinetest`, `rtlat`, `chrec` and `chtone` say how far they've got on stderr every 10 s in a terminal; and
Ctrl-C (or SIGTERM) ends a run early, with the results so far marked "cut short" rather than nothing. A
second Ctrl-C quits at once. `meters <device> <seconds> <every>` prints a line per interval, with its time.

| Tool | What it does | Pass |
|---|---|---|
| `bin/rtlat <device> <out-ch> <in-ch> [clicks] [buffer]` | Round-trip latency. Plays clicks, finds them in the input, and reports the latency the HAL's timestamps don't account for ("hidden") and the estimated DVS round trip | every click found; hidden latency close to the driver's reported total |
| `bin/sinetest <device> <out-ch> <in-ch> <seconds> [buffer]` | Glitch test. Plays a continuous 997 Hz sine and checks every captured sample against the sine recurrence: any dropout, repeat, skip or click breaks it. Analysis starts after the first second | "0 glitches, 0 level drops" |
| `dptest.sh <seconds>` | `sinetest` idle, then under `memload`, plus the driver's counters from its log (debug build) and the load `memload` applied | prints PASS |
| `bin/memload [-t threads] [-m MB-per-thread] [-s seconds]` | A memory-bandwidth load: one thread per core, each copying over buffers far larger than the cache, so the memory system is loaded, not only the cores. At most a quarter of the Mac's memory, and 8 GB, so it never swaps. Runs until stopped (or for the seconds given) and prints the load it applied: "memload: N threads x M MB: X GB/s for S s" | — |
| `restartcheck.sh` | Three streams in a row: each must start cleanly and find all its clicks, and the driver's host process must survive them (`SL_DRIVER_BUNDLE`, default `SL4Device.driver`). It reads the rate once, at the start. With no device or no driver host it says "not run" (exit 2) | prints PASS |
| `driver-host.sh <bundle>` | Prints the pid of the process CoreAudio runs a HAL driver in, "Core Audio Driver (<bundle>)", e.g. `driver-host.sh SL3Device.driver`. A crash in the driver restarts that process, not coreaudiod, so the survival checks (`hwtest.sh`, `restartcheck.sh`) watch it. On a macOS that runs no such processes at all, it prints coreaudiod's pid (the driver is hosted there) and says so on stderr. Exits 1 if the driver has no host (it isn't loaded) | a pid |
| `bin/startcheck <device> <ch> [runs]` | Stale audio at stream start: a stream that plays a tone, then a silent one recorded through the loopback; any signal in the silent one is the earlier stream's audio sent again when capture restarted. It fails, saying why, if the channel isn't an input, IO doesn't start, the silent stream records too little, or the tone doesn't reach the input (no loopback on that channel) | "0 of N" |
| `bin/sl4dbg stall <ms> \| errpkts <n> \| noearly 1\|0` | Debug build only: test hooks (debug commands `0xF3`-`0xF5` through the driver's `sl4h` property, never sent to the box) that stall the driver's USB queue, error capture packets, or switch the early capture read off. (The input safety offset is a setting in every build: `sl4panel safety <ms>`.) | — |
| `bin/chtone <device> <seconds> <ch...>` | A 440 Hz tone on chosen output channels, the way Audio MIDI Setup's test tone plays it | heard on each channel |
| `bin/chrec <device> <seconds> <out.wav>` | Starts IO from cold and records the input, reporting when signal first appears and any dropouts | no dropouts |
| `envelope.py <wav>` | Peak level of a `chrec` recording in 100 ms windows | — |
| `bin/devprobe <device>` | Dumps the HAL properties that output-device pickers check | — |
| `bin/setrate <device> [rate \| try <rate>]` | Prints a device's sample rate and the rates it lists. Given a rate, says whether the device is at it, and otherwise refuses (the SL 4's rate is set on the box); `try` asks the driver anyway and passes if the driver refuses | — |
| `bin/volctl <device> [get \| <dB> [channel] \| main <0..1> \| mute \| unmute]` | Prints or sets a device's output volume and mute through the properties Audio MIDI Setup uses: `<dB>` sets the main volume, or with a channel number that channel's; `main` sets the virtual main volume the way the volume keys do. Note that `rtlat` reads quieter clicks one to three frames later (its fixed threshold catches the converters' pre-ringing sooner on a loud click), so compare latency at the same click level | — |
| `bin/meters <device> [seconds] [every]` | Reads the SL 4 driver's level meters (`sl4m`, what the control panel shows: inputs 1-10, then outputs 1-10) for a while and prints each channel's highest peak in dB. They move only while an app is streaming | — |
| `ratetest.sh <device> [seconds]` | Speaks a sentence on the device at the box's rate and times it; with a time, then waits that long for someone to flip the box's 48/96 kHz control and speaks again at the new rate | speech at the right pitch both times; the device follows the box |
| `logq.sh [minutes] [lines]` | The driver's log, with coreaudiod's and Audio MIDI Setup's relevant lines | — |

Also in `tools/`: `install-sl4.sh` installs a driver build and restarts coreaudiod and the processes that
go stale when it restarts; `restart-audio.sh` does the restart alone.

## Expected results

Measured on an SL 4 (firmware 1.02, connected directly to an Apple Silicon Mac, loopback on Deck 1 or
Aux), with the debug build:

- `restartcheck.sh`: three streams, each with "(4/4 clicks)", then PASS. `startcheck`: "0 of 10".
- `dptest.sh 30`: "0 glitches" idle and loaded, then PASS (measured under the earlier every-core load;
  under `memload` it also prints the GB/s applied, not yet measured on an SL 4).
- `DBG capture packet sizes`: 6 frames per microframe at 48 kHz and 12 at 96 kHz, with about one packet
  in 1200 samples one frame either side (0.4–0.5% of packets at 48 kHz, 0.9–1.1% at 96 kHz), and
  `not live: 0`.
- `rtlat`: hidden latency 130 frames at 48 kHz, 225 at 96 kHz, at every IO buffer size. DVS round trip
  (ms) by IO buffer size:

  | Frames | 32 | 48 | 64 | 96 | 128 | 256 | 512 |
  |---|---|---|---|---|---|---|---|
  | 48 kHz | 7.5 | 8.2 | 8.9 | 10.2 | 11.5 | 16.9 | 27.5 |
  | 96 kHz | 6.5 | 6.8 | 7.2 | 7.8 | 8.5 | 11.2 | 16.5 |

- The `DBG dp` and `DBG early read` counters as for the SL 2 below, with sent − captured within 1–2 frames.

The SL 2 driver (the same engine) at 44.1 kHz, for comparison:

- `restartcheck.sh`: three streams, each "DVS round trip est. 12.2 ms (4/4 clicks)" at a 128-frame
  buffer, then PASS.
- `rtlat "SL 2" 1 1 20 64` (a 64-frame buffer): "DVS round trip est. 9.3 ms".
- `dptest.sh 60` (debug build): "0 glitches" idle and loaded, `memload`'s GB/s for the loaded run, then PASS.
- The debug build's `DBG dp` counters (`logq.sh`): late 0, unscheduled flat after start-up, enqueue refused
  0, resyncs 0, sent − captured within ±2, rewritten samples 0. Its `DBG early read` lines: completion
  found 0 different, SILENCE (not captured yet) 0, least margin above 0.5 ms.
- `sl2dbg stall 100` during a `sinetest`: one gap, shorter than the stall (the 64 one-millisecond capture
  transfers already queued keep receiving audio, so only the rest is lost: about 40 ms for a 100 ms stall),
  the driver logs "Capture: N ms not captured", and the stream carries on. `sl2dbg stall 20`: no gap (the
  early capture read covers it). `sl2dbg errpkts 20`: a gap of about 3 ms, sent − captured within ±2.
  `sl4dbg` gives the same hooks on the SL 4.
