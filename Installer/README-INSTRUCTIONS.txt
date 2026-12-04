========================================================================
        RANE SL4 DRIVER FOR MAC (APPLE SILICON M1 / M2 / M3 / M4)
              Original idea and project by: pepelee (PPLEE)
            Instagram: @pepeleedj (instagram.com/pepeleedj/)
========================================================================

The files in this folder have Spanish names. In English:

  Instalar-Rane-SL4.command     -> Install
  Desinstalar-Rane-SL4.command  -> Uninstall
  Panel-Control-SL4.command     -> Control panel
  Diagnostico-Rane-SL4.command  -> Diagnostic
  Pruebas-Rane-SL4.command      -> Tests (the test kit)
  LEEME-INSTRUCCIONES.txt       -> these instructions, in Spanish

The commands and the installer speak English or Spanish, following your
Mac's language (System Settings -> General -> Language & Region).


1. COMPATIBILITY
----------------
- Processors: any Mac with an Apple Silicon M-series processor (M1, M2, M3,
  M4 and their Pro, Max and Ultra variants), and Intel Macs. Every binary
  is built Universal (arm64 + x86_64).
- Operating system: macOS 12 Monterey, macOS 13 Ventura, macOS 14 Sonoma,
  macOS 15 Sequoia and later.
- Serato DJ Pro and DAWs:
  * Works natively with Serato DJ Pro 2.5.5 (the last Serato version that
    supports the Rane SL4; later versions dropped support for the SL4).
  * Includes the "SL 4 Control Panel" app (in Applications, macOS 13 or
    later), which replaces the "SL 4" pane in System Settings.
  * Works as a 10-input, 10-output sound card (24-bit, 48 / 96 kHz) in
    Ableton Live, Traktor, Mixxx, Logic Pro, Rekordbox and macOS's system
    audio.
- Architecture: a user-space CoreAudio driver (a HAL plug-in on IOUSBHost)
  plus a native SL4Api.framework bridge. It uses NO active kernel
  extensions (.kext), so it does NOT need the Mac's security lowered (SIP /
  Reduced Security) and does not need a restart.
- If Rane's original SL4 driver was installed (its kext, the "SL 4 Audio
  Control Panel" pane and the SL4SettingsService service), the installer
  removes it: this driver replaces it.


2. WHAT'S IN THIS FOLDER
------------------------
- RaneSL4-macOS-Universal.pkg  -> The macOS graphical installer, with
                                  pepelee's (@pepeleedj) logo and credits.
                                  It installs the CoreAudio driver, the
                                  SL4Api.framework library for Serato DJ
                                  Pro 2.5.5, the SL 4 Control Panel app and
                                  the sl4panel, sl4dump and sl4flash tools.
- Instalar-Rane-SL4.command    -> One-click installer (install): removes the
                                  Gatekeeper quarantine and installs
                                  everything.
- Panel-Control-SL4.command    -> Control panel: opens the SL 4 Control
                                  Panel app (or, if it isn't there, shows
                                  the Rane SL4's status in Terminal).
- Desinstalar-Rane-SL4.command -> Uninstall: removes the driver and its
                                  parts, if you want to uninstall it.
- Diagnostico-Rane-SL4.command -> Diagnostic: writes one text file on your
                                  Desktop, to attach to a bug report.
- Pruebas-Rane-SL4.command     -> Tests: the test kit (section 6).
- README-INSTRUCTIONS.txt      -> These instructions.
- LEEME-INSTRUCCIONES.txt      -> These instructions, in Spanish.


3. HOW TO INSTALL IT ON ANY MAC
-------------------------------
There are two ways to install it (both install exactly the same, and
neither needs a restart):

OPTION A (recommended, and quicker):
1. Double-click "Instalar-Rane-SL4.command" (install).
   (If macOS asks whether to open it, right-click it -> Open.)
2. Type your Mac's password when the window asks for it, and press ENTER.
3. Done! The audio engine restarts by itself, and the Rane SL4 works at
   once in Serato DJ Pro 2.5.5, in the SL 4 Control Panel app, and in any
   audio software (Ableton Live, Traktor, Logic Pro, etc.).

OPTION B (with the RaneSL4-macOS-Universal.pkg graphical installer):
1. Right-click "RaneSL4-macOS-Universal.pkg" and choose "Open", to see the
   installer with PPLEE's (@pepeleedj) logo.
2. If macOS warns that the package isn't signed by Apple:
   - Go to "System Settings" -> "Privacy & Security".
   - Scroll to the bottom and click "Open Anyway" next to the warning about
     RaneSL4-macOS-Universal.pkg.
3. Follow the installer's steps and enter your password.

* IF THE OTHER MAC BLOCKS FILES COPIED FROM A USB STICK OR A DOWNLOAD:
  If Apple's security warning appears when you copy the folder to another
  Mac, open the Terminal app and type:
    xattr -cr 
  (with a space at the end), drag this folder into the Terminal window and
  press ENTER. Then open "Instalar-Rane-SL4.command" (install) or the
  ".pkg".

To uninstall, double-click "Desinstalar-Rane-SL4.command" (the
uninstaller), in this folder.


4. USING IT WITH SERATO DJ PRO 2.5.5
------------------------------------
- Download and install Serato DJ Pro 2.5.5 (the last version with official
  support for the Rane SL4).
- On a Mac with an M1/M2/M3/M4 processor, the first time you open an Intel
  app such as Serato DJ Pro 2.5.5, macOS installs Rosetta 2 in one click if
  it isn't installed yet.
- Connect your Rane SL4 by USB and open Serato DJ Pro 2.5.5: it finds the
  interface at once and turns on the ABS / REL / INT and THRU modes.


5. HOW THE DRIVER WORKS DAY TO DAY
----------------------------------
- Hot-plugging: you can plug and unplug the Rane SL4's USB cable at any
  time.
- Audio channels (10 inputs / 10 outputs, 24-bit, 48 or 96 kHz):
    * Channels 1 and 2: Deck 1
    * Channels 3 and 4: Deck 2
    * Channels 5 and 6: Deck 3
    * Channels 7 and 8: Deck 4
    * Channels 9 and 10: Aux (auxiliary input / output)
- Sample rate: the SL4 chooses it itself (48 kHz or 96 kHz, with its
  SAMPLE RATE switch, on the back), not the computer. The driver follows
  it by itself: to change it, set the switch on the SL4. It can't be
  changed from Audio MIDI Setup or from the app. If Serato DJ Pro 2.5.5 is
  open when you change it, it should follow the change and show its
  sample-rate message; if it doesn't, restart it.
- The SL 4 Control Panel app (in Applications):
    * Switches Thru on or off for each deck (Decks 1-4; Aux has no Thru),
      and shows the SL4's sample rate, which of the SL4's USB ports this
      Mac is on, the output volume and level meters.
    * The SL4 doesn't report where its PHONO / CD switches are, so they
      aren't shown: check them on the SL4 itself.
- Output volume: the SL4 has no volume control of its own, so the driver
  provides one (the menu bar, the volume keys and Audio MIDI Setup). It
  applies to everything the SL4 plays, Serato's decks included: if they
  sound quiet, check the SL4's volume.


6. HELPING TO TEST THE DRIVER
-----------------------------
The driver has been tested on one SL4. You can help by running the test
kit on yours (never before a gig):
1. Install the driver (section 3), connect the SL4, and keep your mixer's
   levels low.
2. Double-click "Pruebas-Rane-SL4.command" (tests). It checks the driver
   by itself, then asks a few short questions (press ENTER alone to skip
   one). It takes about 10 minutes.
3. At the end, a zip of results appears on your Desktop. Open a new issue
   with the "SL 4 test results" form, attach the zip, and send it:
   https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/issues/new/choose
For a problem, "Diagnostico-Rane-SL4.command" (diagnostic) writes one text
file on your Desktop: attach it to a "Bug report" issue. Neither keeps
names, serial numbers or personal files.

========================================================================
  Credits: original idea and project by pepelee (PPLEE)
  Instagram: https://www.instagram.com/pepeleedj/ (@pepeleedj)
========================================================================
