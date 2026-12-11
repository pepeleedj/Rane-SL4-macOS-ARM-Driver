# Contributing to the Rane SL 4 macOS driver <!-- per-device: driver name -->

How to work on this driver: set up, build, test with and without a box, and send a pull request. It is for
anyone changing the repository, human or AI agent.

- `README.md` is for users: what the driver does and how to install it.
- `AGENTS.md` holds the rules for the code and what we know about the box: safety, the box's facts, the
  platform lessons, the coding standards, and which tests each kind of change needs. Read it, and
  `docs/SL4-AUDIO-ENGINE.md`, before changing the driver. <!-- per-device: engine doc -->
- `docs/TEST-DESIGN.md` is the design goals for every test that needs a box or a person at one.
- `docs/COMMUNITY-TESTING.md` is how owners test the driver with the test kit.
- `docs/RELEASING.md` is for maintainers: versions, installers, tags and releases.

**Before you run anything on a Mac with a box attached**, read `AGENTS.md`, "Safety first". In short:

- Never send the box's flash or enumeration commands, and never run `sl4flash` or `sl4dump` with a box
  attached, unless a maintainer has asked for that step. <!-- per-device: flasher and dump tool names -->
- Installing a build, and `tools/restart-audio.sh`, restart `coreaudiod`: every audio device on the Mac stops
  for a moment.
- The hardware tests play clicks and a loud tone into the looped-back output, load every CPU core for about
  30 s, and ask you to sleep the Mac.

## 1. Set up

You need a Mac and Xcode's Command Line Tools:

```
xcode-select --install
```

Fork the repository and clone your fork. `gh` names your fork `origin` and this repository `upstream`:

```
gh repo fork pepeleedj/Rane-SL4-macOS-ARM-Driver --clone   # per-device: repository
cd Rane-SL4-macOS-ARM-Driver                               # per-device: repository
```

Every commit is signed. With a GPG key added to your GitHub account:

```
git config commit.gpgsign true
```

For anything that touches the box you also need an SL 4 and a released driver installed once (section 3). <!-- per-device: box -->

## 2. Build and test without a box

```
make plugin DEBUG=1   # the debug driver (diagnostics and debug commands); also checks its kernel buffers
make                  # everything, release build: driver, SL4Api, sl4panel, sl4dump, sl4flash, the control panel app
make mixtest          # the driver's handling of the clients' mix, on the host
make flashargstest    # sl4flash's argument rules; reads no image and touches no device
make kittest          # the test kit's shared steps and validate's checks, with stand-ins; opens no app
make package          # the installer package and zip, into build/, then tools/check-package.sh
```
<!-- per-device: the host-side test targets (SL 2: flashargstest kittest; SL 3: flashargstest flashimagetest;
     Sixty: captest sixctest apisettest miditest midipushtest kittest sixstest simtest mixtest flashargstest
     usbmatchtest) and the list of what make builds -->

`make package` must end with `check-package: PASS`.
It checks the package, the download zip, the end-user scripts, hwtest's prompts and the CHANGELOG. Read that
line yourself: never pipe `make package` through `grep`, `tee` or `head` (`docs/TEST-DESIGN.md`, goal 13).

What `make package` builds stays in `build/`. Don't commit it, and don't copy it over the committed
installers: only a release does that.

## 3. Install a development build, and go back

`make install` replaces the binary inside the installed driver, so install a released driver first, once.
From a checkout of `main`, where the committed package is the latest release:

```
Installer/Install.command
```

Then, from your branch:

```
make install DEBUG=1   # this checkout's debug driver; asks for administrator approval
make install           # this checkout's release driver
./sl4panel status      # "Driver Build" says release or DEBUG; "USB Connected" says YES with the box attached
```
<!-- per-device: the status tool -->

Each install restarts `coreaudiod` and the processes that go stale with it (`AirPlayXPCHelper`, Control
Center, QuickLookUIService). Reopen Audio MIDI Setup if it was open. To try a built SL4Api with Serato DJ Pro
2.5.5, `make api` and then `sudo tools/install-sl4.sh --api`; `sudo tools/install-sl4.sh --restore-api` puts
the previous one back. <!-- per-device: the Api framework and the install script -->

To go back to the released driver, run `Installer/Install.command` from `main` again. To remove the driver
completely, run `Installer/Uninstall.command`.

## 4. Read the driver's log

```
tools/latency/logq.sh 10   # the last 10 minutes: the driver, coreaudiod's lines about the box, Audio MIDI Setup
log stream --level debug --predicate 'subsystem == "com.rane.sl4"'   # live
```
<!-- per-device: the log subsystem -->

A release build logs only connects, disconnects, stream starts and stops, rate changes (where
the box has more than one rate), retries, refusals and errors. A debug build logs much more.

During a hardware run, stream the log to a file with a periodic sync, so a kernel panic can't take the last
seconds with it. `make validate` and `make hwtest` do this themselves (hwtest names its file when it starts and
again at the end). For anything else, in one terminal:

```
script -q -F sl4.log /usr/bin/log stream --level debug --predicate 'subsystem == "com.rane.sl4"'
```
<!-- per-device: the log file's name and the subsystem -->

and in another:

```
while true; do sync; sleep 1; done
```

After a panic, read the panic report's process list (`processByPid`) as well as the backtrace.

## 5. If the Mac's audio gets stuck

If `coreaudiod` stays busy, audio apps hang, or the whole Mac turns slow after an install, restart
`coreaudiod` and `AirPlayXPCHelper` together. Restarting either alone may not clear it.

```
sudo tools/restart-audio.sh
```

## 6. Test with a box

Run every hardware test in your own Terminal window, so its prompts show as they come up.

**The loopback cable:** a cable from Deck 1's output L to Deck 1's input L, with Deck 1's PHONO / CD switch on
CD. Leave it in: a loop through it is harmless. For Aux instead, set `SL_LOOP_CH=9`. <!-- per-device: the loopback -->

**After each change**, install it and run the hardware tests:

```
make install DEBUG=1
make hwtest ARGS="--loopback"
```

The automatic tests come first, at the box's rate. The steps at the box come last: the SAMPLE RATE switch to
the other rate, sleeping the Mac, unplugging and replugging, and Deck 2's PHONO / CD switch. The rate-dependent
tests then run again at the new rate, with nobody needed, and the run ends at it. The first step waits up to
900 s for you to reach the box; a step nobody does is SKIP, not FAIL. `ARGS="--loopback --no-physical"` leaves
the steps at the box out. A release build skips the tests that need the debug build. <!-- per-device: the steps at the box -->
`tools/latency/README.md` has the details and the expected results.

**Once per batch of changes**, before a pull request is marked ready, run a whole validation pass:

```
make validate
```

Before it: the box attached and a released driver installed once (section 3). It starts by listing the
setup (the loopback, and any switch it needs), says when the steps at the box come and how long the run
takes, and waits for Return. It then asks for administrator approval once, checks the setup (any switch the
box reports, then a tone through the loopback), and:

- streams the driver's log to disk, with a periodic sync;
- builds and installs the debug build, and runs hwtest (which runs its rate-dependent tests at each of the box's
  rates itself) and the device's extra checks, if it has any;
- builds this checkout's release package, installs it, measures the round trip, and runs hwtest with the steps
  at the box last;
- checks the driver's log, and prints one summary to paste into the pull request.

It leaves this checkout's release package installed. Everything goes to `build/validate-<date>-<time>/`.
It ends with `PASS` (exit 0), `FAIL` (1), or "not run" (2) when the box or the installed driver is missing.
If anything fails, it prints a command that puts the released driver back.

`ARGS="--no-physical"` leaves out the steps at the box. `ARGS="--serato"` adds a Serato DJ Pro 2.5.5 step,
where the device has one: open it, play, quit. `ARGS="--package <file>"` tests a given package instead of building one.

Its summary ends with a Timings block: the steps at the box and the whole run against the times the texts
give. Where one is not yet timed, or off by more than a quarter, it prints the device-block line to paste:
change it in the same round, naming the run folder it comes from. hwtest's summary lists the seconds of any
test whose label says "(not yet timed)": write that time into the label the same way.
`tools/timings.sh <run folder>` gives each time as the texts write it.

`AGENTS.md`, "Testing", says which further checks each kind of change needs: audio, connect and status,
clients, the flasher.

## 7. The test kit, and tests that need a person

Owners test with the download's `Test-Kit.command` (`docs/COMMUNITY-TESTING.md`). It is for testers, not a
gate. It only asks what `docs/OPEN-QUESTIONS.md` lists: a new question gets a row there first, then a kit step
if a tester can answer it safely.

`tools/kit/sl4kit.sh` and `tools/kit/sl4diag.sh` are the SL 2's kit body, byte for byte, with the SL 4's own
device block between the `# ====` lines. Change the body in the SL 2 first, then copy it. <!-- per-device: the kit's files (the Sixty's kit is its own: tools/kit/, make kit, make kittest) -->

The kit's results hold each step's time and the whole run's, and the diagnostic's report ends with its own.
When a tester's results time something the texts call "not yet timed", or show a stated time is off by more
than a quarter, change the texts in the same round, naming the results they come from;
`tools/timings.sh <results zip>` gives each time as the texts write it.

A test step that needs a person follows `docs/TEST-DESIGN.md`: automatic parts first, no separate gate, and
each prompt two lines, the instruction first:

```
>>> Set the SAMPLE RATE switch (on the back of the SL 4) to 96.
    (waits up to 900 s for the change; phys.rate.flip)
```
<!-- per-device: the example prompt and its control's printed label -->

Name every control and socket by the text printed on the box. `make package` (check 11) checks hwtest's
prompts.

## 8. Commits

- **One bug per commit.** The message gives the symptom, the cause, how it was found and how to test for it
  again. The history is used to hunt regressions and to port fixes between the four drivers.
- **Sign every commit.** Check with `git log --format=%G? upstream/main..HEAD`: every line `G`. A local history
  rewrite (`git rebase`, `git filter-branch`) can drop signatures: check again after one.
- Finish a branch locally (code, comments, build, a read of the whole diff) before pushing it.
- AI-assisted commits keep a `Co-Authored-By:` line, and no session links.
- Stage explicit paths, never `git add -A`.
- **CHANGELOG:** add a line under `## [Unreleased]`, in `### Added`, `### Changed` or `### Fixed`. Each entry is
  one line, never wrapped; `grep -n '^  [^ -]' CHANGELOG.md` must print nothing.
- A fix to the audio engine, connect and status handling or the client interfaces adds an entry to the bug
  catalogue in `docs/SL4-AUDIO-ENGINE.md`. <!-- per-device: engine doc -->
- Comments, code and docs follow `AGENTS.md`, "Coding standards".
- A reference from one file to another, in docs, comments and any other text in the repository, names the file
  and a marker in it that a search finds: a heading, a bug catalogue entry, a function or key name, or a quoted
  string. Never a line number (`file.m:<n>`, "line <n>", `#L<n>`): it goes stale when the file above it changes.
  Commit messages and pull request descriptions are history, and keep what they have. `make package` checks
  it (check-package, check 17).

## 9. Pull requests

Start each branch from an up-to-date `main`:

```
git fetch upstream
git switch -c fix/short-name upstream/main
```

Anyone can contribute: fork the repository on GitHub, push your branch to your fork, and open a pull request
in the usual way. The maintainer reviews and merges it.

```
git push -u origin HEAD
gh pr create -R pepeleedj/Rane-SL4-macOS-ARM-Driver   # per-device: repository
```

- **Keep it focused.** A README restructure goes in a pull request of its own. Several small changes can
  share one branch and one validation run.
- **Leave `VERSION` and the committed installers alone.** The maintainer changes them in a release
  (`docs/RELEASING.md`).
- **The description says what was tested on hardware, on what, and what was not.** Paste `make validate`'s
  summary: it gives the test configuration (box, firmware, rate, USB port, hub depth, build, macOS) and what
  wasn't tested.
- **Once pushed, don't force-push.** Add follow-up commits. To take a newer `main`, merge it:
  `git fetch upstream && git merge upstream/main`.
- A pull request that depends on another is opened after it, so it has the higher number.
- To edit a description, start from the live one: a maintainer may have added to it on GitHub.

## 10. Code shared with the other Rane drivers

The four Rane drivers share their engine and tools:
[SL 2](https://github.com/pepeleedj/Rane-SL2-Macos-ARM-Driver),
[SL 3](https://github.com/pepeleedj/Rane-SL3-Macos-ARM-Driver),
[SL 4](https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver) and
[Sixty-series](https://github.com/ben-xo/Rane-SL2-SL3-SL4-Sixty-macOS-ARM-Driver).

`tools/shared.txt` lists the files that are the same in all four: word for word, or except a device block
between `# ====` lines (`tools/validate.sh`, `tools/hwtest.sh`, and the SL drivers' kit and diagnostic), each
with its md5 and the names its device block must set. `make package` fails on a mismatch (check-package's check
16), so a shared file changes in all four in the same round, with its line in `tools/shared.txt`.
`CONTRIBUTING.md` is shared too, except the lines marked per-device.

A change to one of them starts in the SL 2's repository, which is the reference, wherever the problem was
found. The other three then copy it unchanged, apart from their device block, with the same commit message,
naming the commit it came from. If you find a problem in a shared file in another driver, say so in your pull
request, and the maintainers carry it to the SL 2 and the others.
A fix to the shared engine goes into every driver that has the same code: port it as it is, with the same
names, structure, comments and commit split, and adapt only what the hardware needs.

## 11. What never goes in the repository

- Rane's firmware, binaries or disassembly, extracted images, and the flasher's backups. They stay in
  git-ignored or local folders.
- Anything from `build/`, and installers rebuilt outside a release.
- Local debug material.
- Personal details in test results. Results name the test configuration, not the person or the history of
  their box.

## 12. Releases

Maintainers only: `docs/RELEASING.md`.
