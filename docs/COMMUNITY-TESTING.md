# Testing the SL 4 driver: how you can help

This driver has been tested on one SL 4, on one Mac. Much of what it relies on was worked out from Rane's
old driver and the SL 4's firmware, not seen on a box. If you have an SL 4, the test kit in the download
checks the driver on yours in about 10 minutes, and asks you a few short questions. You send back one zip
file. Every answer settles a question in `docs/OPEN-QUESTIONS.md`.

**Never test before a gig.** Keep your mixer's master, booth and headphone levels low: the kit plays quiet
tones.

## 1. What we want to find out, and why

| We want to know | Why it matters | Who can answer |
|---|---|---|
| Does it work on your Mac, your macOS and your USB ports and hubs? | It has run on one setup only | everyone |
| Does audio come out of the SL 4 and go in? | The basics, on a box other than ours | everyone |
| Does the SL 4 report anything when you flip a PHONO / CD switch? | The driver could then show the switches | everyone, with driver 1.4.2 or later |
| Is a power supply plugged in, and what does the box report for it? | The box may switch its decks to thru at power-up by it | everyone |
| Does every box send its audio in the same format? | The driver reads capture early, relying on it | everyone (automatic) |
| Does Serato DJ Pro 2.5.5 follow the SAMPLE RATE switch every time? | It needs the driver's help to notice | Serato DJ Pro 2.5.5 users |
| Does USB A work as USB B does? | Only USB B has been tested | anyone who can move the cable |
| Does it work on an Intel Mac, with Rane's own control panel? | Only Apple silicon has been tested | Intel Mac owners |

What we don't ask of testers, and why:
- **Two computers on the SL 4 at once** (one on USB A, one on USB B). The driver doesn't handle it yet: one
  computer starting or stopping can switch the decks the other is playing through. If you use two computers,
  say so in your issue.
- **Firmware updates.** The kit never writes to the SL 4, and never runs a firmware tool. Firmware is updated
  only by the maintainers.

## 2. Before you start

You need:
- the SL 4, connected to the Mac by USB, with its decks cabled to your DJ mixer as you use them;
- the driver installed from the download (`Instalar-Rane-SL4.command`), version 1.4.2 or later;
- headphones or speakers on the mixer, turned down;
- Serato DJ Pro 2.5.5, only if you use it. The kit never opens or closes it.

## 3. Running the test kit

1. Open the download's `Installer` folder and double-click **`Pruebas-Rane-SL4.command`** ("tests"). If
   macOS asks whether to open it, right-click it and choose Open.
2. A Terminal window opens. The kit speaks English or Spanish, following your Mac's language.
3. First it checks things by itself, for less than a minute. You don't need to do anything yet.
4. Then it asks you short questions, one at a time. Each starts with `>>>`, and the line under it says how
   long it waits. Type your answer and press Enter. **To skip a question, just press Enter.** A question you
   skip, or don't answer in time, is marked SKIP: that's fine.
5. At the end it writes **one zip on your Desktop**, named `rane-sl4-results-<date>.zip`.

If you close the window or press Control-C, the kit stops and still writes the zip with what it has.

## 4. What each step asks, and what to expect

| Step | What you'll see or do | What's normal |
|---|---|---|
| Automatic checks | Lines starting `DONE`: your Mac, the driver, the SL 4's firmware and USB link, then 10 seconds of silence played through the driver | All `DONE`. A `FAIL` line says what went wrong |
| Which socket? | Type **A** or **B**: which socket the USB cable is in, USB A or USB B | Either |
| Power supply? | Type **y** or **n**: is a power supply plugged into the SL 4? | Either |
| The tone | Bring up the mixer channel for the SL 4's **Deck 1** output: a quiet tone is playing there. Type **y** if you hear it, **n** if not | You hear a steady tone |
| PHONO / CD | Turn that channel down, then flip Deck 1's **PHONO / CD** switch and back. Type **y** | Nothing visible happens: the kit reads what the SL 4 reports |
| Serato (only if Serato DJ Pro 2.5.5 is installed) | If Serato is playing through the SL 4: move the **SAMPLE RATE switch, on the back of the SL 4**, to the other side; wait 10 seconds; move it back. Then type **y** if Serato showed its sample-rate message each time and played on | Serato shows its message and carries on |
| The installer | Type **y** or **n**: was the installer's window in your Mac's language? | Yes |
| USB A (optional, if you're on USB B) | Move the USB cable from USB B to USB A, then answer the tone question again. Type **n** to skip | The tone plays on USB A as on USB B |
| Rane's control panel (Intel Macs only, optional) | If you have Rane's own SL 4 control panel, open it: does it show the SL 4, and do its THRU switches work? | Yes |

## 5. Sending the results

1. Open a new issue on GitHub: <https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/issues/new/choose>
   and choose **SL 4 test results**. (You need a free GitHub account.)
2. Fill in the short form: your setup, and anything you noticed.
3. Drag the zip from your Desktop into the form's box for it, and submit.

Something wrong outside the kit? Double-click **`Diagnostico-Rane-SL4.command`** ("diagnostic"). It writes one
text file on your Desktop, `rane-sl4-diagnostic-<date>.txt`. Open a **Bug report** issue, say what happened,
and attach that file.

## 6. What the zip holds, and what it never holds

The zip holds:
- `results.txt`: one line per step (its result, the step's name, the questions it answers, and what was seen),
  then a summary and your setup: the SL 4's firmware and USB port and link, the driver's version, macOS, and the
  Mac's model;
- the diagnostic: which of the driver's and Rane's files are installed, the SL 4's USB details, `sl4panel`'s
  status, Serato DJ Pro's version, and the driver's log during the run.

It never holds your name, your Mac's name, its serial number, anything from your home folder (a path there
becomes `~`), the SL 4's serial number (only "RH.01.00", which every SL 4 has, or "other"), other devices'
names, or network details. Read the files before you attach them: they are plain text.

## 7. For maintainers: reading results

- Each line of `results.txt` is `RESULT<tab>step<tab>question IDs<tab>what was seen`, RESULT being DONE,
  FAIL or SKIP. The IDs are `docs/OPEN-QUESTIONS.md`'s; its "Kit step" column maps each question to its steps.
- An answer becomes a [measured] fact where the question's "Used in" column says, with the configuration from
  the summary, and the question moves to "Answered" there. One tester's answer settles a question about their
  box; "every box" questions (USB-04, FMT-01, FW-01) need several.
- BOX-02 needs the driver line "The box sent a report of a type the driver doesn't know", which only a driver
  of 1.4.2 or later logs: check the driver's version in the summary before reading "none" as an answer.
- The kit's design is `docs/TEST-DESIGN.md`'s: automatic checks first, prompts that lead with the instruction,
  generous waits, SKIP for a step nobody did, results printed as they come, and one zip.
