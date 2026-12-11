CC = clang
ARCH = -arch arm64 -arch x86_64
VERSION ?= $(shell tr -d '[:space:]' < VERSION)
ifeq ($(VERSION),)
$(error no version: VERSION is missing or empty)
endif
CFLAGS = -fobjc-arc -O2 -mmacosx-version-min=12.0 -DSL4_VERSION=\"$(VERSION)\"
# make plugin DEBUG=1 builds the driver with its streaming diagnostics and its debug commands
# (tools/latency/bin/sl4dbg: test hooks); make install DEBUG=1 also installs it
PLUGIN_DEFS = $(if $(DEBUG),-DSL4_DEBUG=1)
# the device's file-name prefix, as in tools/kit/<SLUG>kit.sh (make kittest)
SLUG = sl4

all: plugin api panel dump flash controlpanel

plugin:
	$(CC) $(ARCH) -bundle $(CFLAGS) $(PLUGIN_DEFS) -Iplugin -framework Foundation -framework CoreAudio -framework IOKit -framework IOUSBHost plugin/SL4Device.m -o SL4Device
	tools/check-kernel-buffers.sh SL4Device

# every buffer the driver and sl4flash hand to the kernel is page-safe: the transaction lists aligned in
# the built driver (check-txlists, docs/SL4-AUDIO-ENGINE.md bug catalogue entry 11), and no IO buffer
# made on the heap (AGENTS.md, "Platform lessons"); make plugin runs it too
check-kernel-buffers:
	tools/check-kernel-buffers.sh SL4Device

# the transaction lists' alignment alone (part of check-kernel-buffers)
check-txlists:
	tools/check-txlists.sh SL4Device

# build the driver and install it into the installed driver bundle, then restart coreaudiod
# (tools/install-sl4.sh; asks for administrator approval). The release package must be installed first.
# make install DEBUG=1 installs a debug build; make install puts a release build back.
install: plugin
	sudo tools/install-sl4.sh

api:
	$(CC) $(ARCH) -dynamiclib $(CFLAGS) -install_name /Library/Frameworks/SL4Api.framework/Versions/A/SL4Api -current_version $(VERSION) -compatibility_version 1.0.0 -framework Foundation -framework CoreAudio -framework IOKit -Iplugin tools/SL4Api.m -o SL4Api

panel:
	$(CC) $(ARCH) $(CFLAGS) -framework Foundation -framework CoreAudio -framework IOKit -Itools -Iplugin tools/sl4panel.m tools/SL4Passthrough.m -o sl4panel

dump:
	$(CC) $(ARCH) $(CFLAGS) -Itools -Iplugin -framework Foundation -framework CoreAudio -framework IOKit -framework IOUSBHost tools/sl4dump.m tools/SL4Passthrough.m -o sl4dump

flash:
	$(CC) $(ARCH) $(CFLAGS) -Itools -Iplugin -framework Foundation -framework CoreAudio -framework IOKit -framework IOUSBHost tools/firmware/sl4flash.m tools/SL4Passthrough.m -o sl4flash

# flashargstest: sl4flash's argument rules (exactly one action, and the options that go with it), on a
# build that stops after parsing them: reads no image and touches no device (tools/firmware/test-sl4flash-args.sh);
# and the lens-40 guard against an attached Rane device, against a stand-in ioreg (tools/firmware/test-rane-attached.sh)
flashargstest:
	tools/firmware/test-sl4flash-args.sh
	tools/firmware/test-rane-attached.sh

# kittest: the shared test-kit code (the Serato step, the diagnostic's Serato list) and validate's Serato step and
# driver-log check, with stand-ins: no box, no app opened, nothing installed (tools/kit/kittest.sh)
kittest:
	tools/kit/kittest.sh $(SLUG)

# mixtest: what the driver does to the clients' mix (plugin/SL4Mix.h: data that isn't audio silenced,
# the conversion to the box's samples), on the host: no box needed (tools/test-mix.c)
mixtest:
	@T=$$(mktemp -d) && $(CC) -O2 -Wall -Werror -Iplugin tools/test-mix.c -o $$T/test-mix && $$T/test-mix; rc=$$?; rm -rf $$T; exit $$rc

# SL 4 Control Panel.app (SwiftUI, universal), in the repository root
controlpanel:
	tools/controlpanel/build-app.sh

# the installer package and download zip, built into build/ (VERSION=x.y.z, default from VERSION)
package:
	Installer/build-pkg.sh $(VERSION)
	tools/check-package.sh build/RaneSL4-macOS-Universal.pkg $(VERSION)

# sl4apitest: checks SL4Api as Serato DJ Pro 2.5.5 uses it (run the x86_64 slice with arch -x86_64)
apitest:
	$(CC) $(ARCH) -O2 tools/sl4apitest.c -o sl4apitest

# latency and glitch test tools (tools/latency/README.md), built into tools/latency/bin
LATENCY_TOOLS = rtlat sinetest chtone chrec devprobe setrate sl4dbg volctl meters startcheck memload
latency: $(addprefix tools/latency/bin/,$(LATENCY_TOOLS))

tools/latency/bin/%: tools/latency/%.c tools/latency/common.h
	@mkdir -p tools/latency/bin
	$(CC) -O2 -framework CoreAudio -framework CoreFoundation -framework AudioToolbox $< -o $@

# a whole validation pass in one window (tools/validate.sh, docs/TEST-DESIGN.md goal 1a): it installs the
# debug build and then the release package itself (it asks for administrator approval once), captures the driver's log,
# runs every automatic check, the steps at the box last, and prints one summary. It opens with the setup (Deck 1's
# output L to Deck 1's input L by default; SL_LOOP_CH=9 for AUX) and when you're needed (measured times), and
# checks the setup before the long automatic part; the package installed once before. ARGS="--package <pkg>" tests a given package, "--serato" adds a Serato DJ Pro 2.5.5
# step, "--no-physical" leaves out the steps at the box.
validate: panel apitest latency
	tools/validate.sh $(ARGS)

# the hardware tests in one run (tools/hwtest.sh), on the installed driver with a box attached
# (install a debug build first, make install DEBUG=1, to also run the debug-only tests):
#   make hwtest ARGS="--loopback"   with the loopback cable in (Deck 1 Out L to Deck 1 In L); add
#                                   --no-physical to skip the steps that need someone at the box
#                                   (the SAMPLE RATE switch, sleep, unplug and replug)
hwtest: panel apitest latency flash
	tools/hwtest.sh $(ARGS)

clean:
	rm -f SL4Device SL4Api sl4panel sl4apitest sl4dump sl4flash
	rm -rf tools/latency/bin "SL 4 Control Panel.app" build

.PHONY: all plugin check-kernel-buffers check-txlists install api panel dump flash flashargstest mixtest controlpanel package apitest latency hwtest validate clean kittest
