// common.h — shared by the latency tools.
#pragma once
#include <CoreAudio/CoreAudio.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

// The first CoreAudio device whose name contains `sub` (e.g. "SL 4"), or kAudioObjectUnknown.
static AudioObjectID find(const char *sub) {
    // List the devices (up to 64).
    AudioObjectPropertyAddress a = { kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    UInt32 sz = 0; AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &a, 0, NULL, &sz);
    AudioObjectID ids[64]; if (sz > sizeof ids) sz = sizeof ids;
    AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, NULL, &sz, ids);
    // Return the first whose name contains `sub`.
    for (UInt32 i = 0; i < sz / sizeof(AudioObjectID); i++) {
        CFStringRef nm = NULL; UInt32 s = sizeof(CFStringRef);
        AudioObjectPropertyAddress na = { kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
        if (AudioObjectGetPropertyData(ids[i], &na, 0, NULL, &s, &nm) || !nm) continue;
        char buf[256]; CFStringGetCString(nm, buf, sizeof buf, kCFStringEncodingUTF8); CFRelease(nm);
        if (strstr(buf, sub)) return ids[i];
    }
    return kAudioObjectUnknown;
}

// The tools take the device, its channels and its rate once, at the start, and don't follow a change
// (docs/TEST-DESIGN.md, goal 11). stop_if_device_changes() makes one say so and stop, exit status 3, if the device
// goes away (the SL 4 unplugged, the driver reloaded) or its rate changes during the run, rather than
// report what it measured after that. Run the tool again on the device as it is then.
static inline OSStatus device_change_listener(AudioObjectID o, UInt32 n, const AudioObjectPropertyAddress *a, void *tool) {
    for (UInt32 i = 0; i < n; i++) {
        UInt32 alive = 1, sz = sizeof alive;
        if (a[i].mSelector == kAudioDevicePropertyDeviceIsAlive &&
            (AudioObjectGetPropertyData(o, &a[i], 0, NULL, &sz, &alive) != noErr || !alive)) {
            fprintf(stderr, "%s: the device went away (unplugged, or the driver reloaded): this tool doesn't follow a "
                            "replug, so it stops here; run it again\n", (const char *)tool);
            _exit(3);
        }
        if (a[i].mSelector == kAudioDevicePropertyNominalSampleRate) {
            fprintf(stderr, "%s: the device's sample rate changed: this tool reads it once, at the start, so it stops "
                            "here; run it again\n", (const char *)tool);
            _exit(3);
        }
    }
    return noErr;
}
static inline void stop_if_device_changes(AudioObjectID d, const char *tool) {
    // The HAL's own thread delivers the notifications: the tools run no run loop.
    CFRunLoopRef none = NULL;
    AudioObjectPropertyAddress rl = { kAudioHardwarePropertyRunLoop, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    AudioObjectSetPropertyData(kAudioObjectSystemObject, &rl, 0, NULL, sizeof none, &none);
    AudioObjectPropertyAddress alive = { kAudioDevicePropertyDeviceIsAlive, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    AudioObjectPropertyAddress rate = { kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    AudioObjectAddPropertyListener(d, &alive, device_change_listener, (void *)tool);
    AudioObjectAddPropertyListener(d, &rate, device_change_listener, (void *)tool);
}

// Results as the run goes (docs/TEST-DESIGN.md, goal 8). run_for() stands in for a tool's wait while it streams: it
// makes stdout line-buffered (so a pipe gets each line as it's printed), says how far it has got on stderr
// every 10 s when that's a terminal, and ends the wait early on Ctrl-C or SIGTERM, so the tool still reports
// what it measured until then, marked as cut short. A second Ctrl-C quits at once. Returns the seconds
// waited.
static volatile sig_atomic_t g_cut_short;
static void cut_short_handler(int sig) {
    if (g_cut_short) _exit(128 + sig);
    g_cut_short = 1;
}
static inline void report_as_you_go(void) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    signal(SIGINT, cut_short_handler);
    signal(SIGTERM, cut_short_handler);
}
static inline double run_for(double secs, const char *tool) {
    report_as_you_go();
    double t = 0;
    while (t < secs && !g_cut_short) {
        double step = secs - t < 0.1 ? secs - t : 0.1;
        usleep((useconds_t)(step * 1e6));
        t += step;
        if (isatty(STDERR_FILENO) && (int)(t / 10) != (int)((t - step) / 10) && t < secs)
            fprintf(stderr, "%s: %.0f of %.0f s\n", tool, t, secs);
    }
    if (g_cut_short) printf("(cut short after %.1f of %.1f s: the results below cover only that)\n", t, secs);
    return t;
}
