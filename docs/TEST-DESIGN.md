# Design goals for the hardware tests

These hold for every test that needs a box or a person at one, in the Rane SL 2, SL 3 and SL 4 drivers and the
Sixty-series driver alike: `hwtest`, the latency and glitch tools, a validation run, and the Sixty-series test
kit. "The box" is the SL box or the Sixty-series mixer under test. The person running a test may be the
maintainer or a tester who has never seen the code; the goals are the same for both. This file is the same,
word for word, in all four drivers.

## Running it

1. **Easy to run, with as few manual steps as possible.** One test pass per batch of changes, not one per pull
   request. The person runs it in their own terminal from one message of commands, in order, and pastes the
   output back.

1a. **One command, one window.** A validation run is one script (such as `tools/validate.sh`) in one terminal.
    It starts and stops the driver's log capture and its periodic sync itself, switches builds and installs
    them itself with one `sudo` prompt, runs every automatic check in order (restarts, the glitch test under
    load, stress, a HID replug, the log check), ends with `hwtest`'s physical steps, and prints one summary to
    paste for the whole run. Its helpers need no arguments.
2. **Automatic parts first.** Nothing asks for the person until the physical part begins, and the first
   physical step's own wait is the gate: no separate "ready?" Enter, and no up-front list for them to read and
   then act on.
3. **Physical steps are minimised.** Every step must test something the change needs. Never add one for a
   condition that doesn't matter: the loopback cable stays in (a loop through it is harmless), and the wiring
   and hub depth stay as they are.
4. **Safe with whatever is attached.** Nothing writes to a box's firmware or EEPROM in a test run. A flasher
   runs only as an approved step, behind the attached-device guard (`rane-attached.sh`) where a script runs
   it.

## Prompts

5. **Each physical prompt is clear and stands alone.** It leads with the instruction, names the control by the
   text printed on the box, disambiguated (the SL 3's LEFT (3-4) switch, the SL 4's SAMPLE RATE switch on the
   back, a Sixty-Four's leftmost fader, printed DECK 3), and makes sense without reading anything else. It asks
   only for checks the box can show: the SL 2 has no THRU lamps, so its thru is checked by ear at the mixer,
   in Serato's deck display or with the panel; only the SL 4 has THRU lamps. Machine detail (the wait, the step
   id) goes on the next line, after it, never translated:
   ```
   >>> Flip the LEFT (3-4) switch to PHONO.
       (waits up to 300 s for the change; phys.switch.left.flip)
   ```
   A typed answer, where a tool asks for one, ends its instruction with the keys to press, and its second line
   is `    (waits for your answer; <id>)`.
6. **Easy for a session to detect.** Sessions read the output line by line, so a prompt must be a complete
   line, newline-terminated and flushed at once, starting with the fixed marker `>>>`. A prompt left at the
   end of a line without a newline isn't seen until after the step, which defeats the point.
7. **Generous waits, and lateness isn't failure.** A wait allows for walking to the box: 300 s or more, and
   longer for the first physical step, which is also the gate. A physical step nobody does is reported as
   SKIP with the reason, not as a failure of the driver.

## Output

8. **Results print as the run goes,** not only at the end, so an interrupted run still leaves its results.
9. **A short summary at the end** that's easy to paste: passed, failed and skipped counts, each failure's name
   and one-line reason, and the test configuration (box, firmware, rate, USB port, hub depth, build, macOS). No
   personal details.
10. **Say what wasn't tested,** and why, in the summary and in the pull request.
11. **Tools say what they assume.** A tool that doesn't follow a rate change or a replug says so, or refuses,
    rather than reporting nonsense.

## Evidence

12. **The driver's log streams to disk with a periodic sync** during every hardware run, so a crash can't take
    the last seconds with it: reading the log afterwards (`log show`) loses what a crash cut off.
13. **Every claim comes from a check that ran** and whose output was read, and a gate's result is never piped
    away before what depends on it runs (a push on a `check-package: PASS` is tested in the shell, never
    chained after a `grep` of the build's output).
