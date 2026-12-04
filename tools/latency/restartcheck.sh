#!/bin/bash
# restartcheck.sh — three streams in a row. Each must start the deep schedule cleanly (no "Failed to
# claim", no refused enqueues) and find all its loopback clicks, and the driver's host process must
# survive them all. Works with release and debug builds. It measures at the device's rate as it finds it,
# read once at the start: a rate change during the run isn't followed. Exit status 0 = pass, 1 = fail,
# 2 = not run (no device, or no driver host): no result either way.
S=$(dirname "$0")
B="$S/bin"                                   # built by: make latency
DEV=${SL_DEVICE:-SL 4}                       # CoreAudio device name (substring)
SUBSYS=${SL_LOG_SUBSYSTEM:-com.rane.sl4}     # the driver's os_log subsystem
LOOP=${SL_LOOP_CH:-1}                        # the looped-back channel: 1 = Deck 1 L, 9 = Aux L (Out to In)
BUNDLE=${SL_DRIVER_BUNDLE:-SL4Device.driver} # the driver's bundle: its host is "Core Audio Driver (<bundle>)"
start=$(date '+%Y-%m-%d %H:%M:%S')
fail=0
# The device, and its rate, read once. No device is "not run", not a failure.
rate=$("$B/setrate" "$DEV" 2>/dev/null | grep -oE '[0-9]{5,6}' | head -1)
[ -n "$rate" ] || { echo "not run: no \"$DEV\" device (is the box connected, and the driver loaded?)"; exit 2; }
echo "$DEV at $rate Hz (read once: a rate change during the run isn't followed)"
# The driver's host process before the streams (a crash in the driver restarts it: driver-host.sh). None
# means the driver isn't loaded: "not run" too.
host=$("$S/driver-host.sh" "$BUNDLE") || { echo "not run: the driver's host process wasn't found (is the driver loaded?)"; exit 2; }

# Three streams, each measuring round-trip latency with 4 clicks.
for i in 1 2 3; do
    echo -n "stream $i: "
    line=$("$B/rtlat" "$DEV" "$LOOP" "$LOOP" 4 128 | grep -E 'mean|not found' | head -1)
    echo "$line"
    echo "$line" | grep -q '(4/4 clicks)' || fail=1
done

# What the driver logged for them.
sleep 1
log=$(/usr/bin/log show --start "$start" --style compact --predicate "subsystem == \"$SUBSYS\"" 2>/dev/null \
    | grep -E 'Deep-schedule playback started|Failed to claim|enqueue refused|dp result' | sed -E 's/.*\] \[SL4\] //')
echo "$log"
# Pass only if all three streams started, none failed to claim, and no enqueue was refused.
[ "$(echo "$log" | grep -c 'Deep-schedule playback started')" -ge 3 ] || { echo "FAIL: fewer than 3 streams started"; fail=1; }
echo "$log" | grep -qE 'Failed to claim|enqueue refused for frame' && { echo "FAIL: a stream did not start cleanly"; fail=1; }
# The driver's host survived the three streams.
if [ -n "$host" ]; then
    host2=$("$S/driver-host.sh" "$BUNDLE" 2>/dev/null)
    [ "$host2" = "$host" ] && echo "driver host pid $host kept" \
        || { echo "FAIL: the driver's host process restarted (pid $host -> ${host2:-gone})"; fail=1; }
fi
[ $fail = 0 ] && echo "PASS" || echo "FAIL"
exit $fail
