// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * sl4panel.m — Rane SL 4 status and control from the command line
 *
 * Works while CoreAudio / Serato is streaming: everything goes through the SL4Device HAL plug-in
 * ('sl4s' status, 'sl4h' commands, 'sl4i' input safety offset), which holds the box.
 *
 *   sl4panel [status]           the box's and the driver's state
 *   sl4panel usb|thru [1-4]     each deck's (or one deck's) output: USB audio or analog thru
 *   sl4panel rate               the sample rate (chosen on the box; the computer cannot set it)
 *   sl4panel safety [ms]        the input safety offset setting
 *   sl4panel watch [seconds]    the box's reports as they arrive (default 60 s), after a state dump
 *   sl4panel stream [seconds] [1-4|aux]
 *                               stream for that long (default 10 s): silence, or a quiet tone on one of the
 *                               box's outputs (printed 1-4 and AUX); each input's peak every second
 *
 * The SL 4's PHONO/CD switches are not reported to the computer, so they are not shown.
 */
#import <Foundation/Foundation.h>
#import <CoreAudio/CoreAudio.h>
#import <IOKit/IOKitLib.h>
#import <IOKit/usb/IOUSBLib.h>
#import "SL4Passthrough.h"
#include "SL4Status.h"   /* the driver's status packet ('sl4s') */
#include <sys/time.h>
#include <math.h>
#include <signal.h>
#include <stdatomic.h>

#ifndef SL4_VERSION
#error "SL4_VERSION is set by the Makefile, from VERSION"
#endif
#define kSL4PropStatus      'sl4s'
#define kSL4PropInSafety    'sl4i'
#define kSL4PropUnsolQueue  'sl4q'    /* this process's queued reports from the box, 64 bytes each */

#define SL4_VENDOR_ID       0x1cc5
#define SL4_PRODUCT_ID      0x000f    /* the SL 4 */
#define SL4_PRODUCT_ID_ALT  0x0010    /* the same box after 0x1a (alternate product ID) */
#define SL4_BCD_BOOT        0x9900    /* bcdDevice of a box in its firmware updater */

#define SL4_DECKS           4
#define SL4_CMD_HIDI        0x41      /* [5] message length, [6..] MIDI bytes; reply 0x41 = queued, 0xFE = refused */
#define SL4_MIDI_NOTE_OFF   0x80      /* channel 1: a deck's thru off (USB audio) */
#define SL4_MIDI_NOTE_ON    0x90      /* channel 1: a deck's thru on (analog thru) */
#define SL4_NOTE_THRU_DECK1 0x5C      /* decks 1-4: notes 0x5C-0x5F */

/* ANSI colours for warnings, used only when stdout is a terminal. */
static const char *warn_on(void)  { return isatty(STDOUT_FILENO) ? "\033[31m" : ""; }
static const char *warn_off(void) { return isatty(STDOUT_FILENO) ? "\033[0m" : ""; }

/* An SL 4 in the USB registry, under either product ID. The driver only lists its device while a box
   is attached, so this tells "no box" from "driver not loaded". Sets *boot_mode if the box is in its
   firmware updater (bcdDevice 0x9900). */
static bool sl4_on_usb(bool *boot_mode) {
    const int pids[] = { SL4_PRODUCT_ID, SL4_PRODUCT_ID_ALT };
    for (size_t i = 0; i < sizeof pids / sizeof pids[0]; i++) {
        /* Match USB devices with the SL 4's vendor and product IDs. */
        CFMutableDictionaryRef m = IOServiceMatching(kIOUSBDeviceClassName);
        if (!m) return false;
        int v = SL4_VENDOR_ID, p = pids[i];
        CFNumberRef vn = CFNumberCreate(NULL, kCFNumberIntType, &v);
        CFNumberRef pn = CFNumberCreate(NULL, kCFNumberIntType, &p);
        CFDictionarySetValue(m, CFSTR(kUSBVendorID), vn);
        CFDictionarySetValue(m, CFSTR(kUSBProductID), pn);
        CFRelease(vn); CFRelease(pn);
        io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, m);
        if (!svc) continue;
        /* Found: read its bcdDevice to tell the firmware updater from running firmware. */
        int bcd = 0;
        CFTypeRef r = IORegistryEntryCreateCFProperty(svc, CFSTR(kUSBDeviceReleaseNumber), NULL, 0);
        if (r) {
            if (CFGetTypeID(r) == CFNumberGetTypeID()) CFNumberGetValue(r, kCFNumberIntType, &bcd);
            CFRelease(r);
        }
        *boot_mode = bcd == SL4_BCD_BOOT;
        IOObjectRelease(svc);
        return true;
    }
    return false;
}

/* A deck number on the command line, 1-4, as an index 0-3; -1 if it isn't one. */
static int deck_index(const char *arg) {
    char *end = NULL;
    long n = strtol(arg, &end, 10);
    return (end && *end == 0 && n >= 1 && n <= SL4_DECKS) ? (int)n - 1 : -1;
}

/* Switch one deck's thru with a Hidi message (0x41): Note On of its note = analog thru, Note Off = USB
   audio, channel 1, velocity 0. True if the box queued it. */
static bool set_thru(AudioObjectID dev, int deck, bool thru) {
    uint8_t req[SL4_REPORT] = { SL4_CMD_HIDI }, reply[SL4_REPORT];
    req[5] = 3;
    req[6] = thru ? SL4_MIDI_NOTE_ON : SL4_MIDI_NOTE_OFF;
    req[7] = (uint8_t)(SL4_NOTE_THRU_DECK1 + deck);
    req[8] = 0;
    return sl4h_command(dev, req, reply);
}

/* The driver's status ('sl4s'); a shorter packet (an older driver) is zero-filled. */
static bool read_status(AudioObjectID dev, SL4StatusPacket *s) {
    AudioObjectPropertyAddress a = { kSL4PropStatus, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    CFDataRef d = NULL;
    UInt32 sz = sizeof(d);
    if (AudioObjectGetPropertyData(dev, &a, 0, NULL, &sz, &d) != noErr || !d) return false;
    memset(s, 0, sizeof *s);
    CFIndex n = CFDataGetLength(d);
    memcpy(s, CFDataGetBytePtr(d), (size_t)(n < (CFIndex)sizeof *s ? n : (CFIndex)sizeof *s));
    CFRelease(d);
    return true;
}

static const char *rate_name(uint32_t hz) {
    return hz == 48000 ? "48 kHz" : hz == 96000 ? "96 kHz" : "?";
}

static const char *port_name(uint8_t port) {
    return port == 1 ? "A" : port == 2 ? "B" : "?";
}

static void print_status(AudioObjectID dev) {
    /* Read the driver's status ('sl4s'). */
    SL4StatusPacket s;
    if (!read_status(dev, &s)) {
        printf("Error: Could not read SL 4 status from CoreAudio HAL.\n");
        return;
    }

    /* Print it; a box in its firmware updater has no other status to show. */
    printf("==================================================\n");
    printf("  Rane SL 4 — Hardware & CoreAudio Status\n");
    printf("==================================================\n");
    printf("  USB Connected : %s\n", s.connected ? "YES" : "NO");
    printf("  Driver Build  : %s\n", s.debug_build ? "DEBUG" : "release");
    if (s.boot_mode) {
        printf("  Firmware      : %sNOT RUNNING — the box is in its firmware updater%s\n", warn_on(), warn_off());
        printf("                  it passes no audio until its firmware is written again\n");
        printf("==================================================\n");
        return;
    }
    printf("  Streaming I/O : %s\n", s.streaming ? "ACTIVE" : "IDLE");
    printf("  Sample Rate   : %u Hz (the device's)\n", s.sample_rate);
    /* The box's own rate (0x4A), asked now; the driver's last-known one if the box doesn't answer. */
    uint32_t box_hz = 0;
    if (!(s.connected && sl4h_rate(dev, &box_hz))) box_hz = s.box_rate;
    if (box_hz) printf("  Box Rate      : %u Hz%s\n", box_hz, box_hz == s.sample_rate ? "" : " (the device is following it)");
    else        printf("  Box Rate      : not known\n");
    /* The firmware, flagged if it is older than the newest Rane released. */
    bool known = s.version_maj || s.version_min;
    bool old = known && (s.version_maj < SL4_FIRMWARE_CURRENT_MAJOR ||
                         (s.version_maj == SL4_FIRMWARE_CURRENT_MAJOR && s.version_min < SL4_FIRMWARE_CURRENT_MINOR));
    if (!known)   printf("  Firmware Ver  : not known\n");
    else if (old) printf("  Firmware Ver  : %s%u.%02u (older than %d.%02d, the current firmware)%s\n", warn_on(), s.version_maj, s.version_min,
                         SL4_FIRMWARE_CURRENT_MAJOR, SL4_FIRMWARE_CURRENT_MINOR, warn_off());
    else          printf("  Firmware Ver  : %u.%02u\n", s.version_maj, s.version_min);
    printf("  Serial Number : %s\n", s.serial[0] ? (const char *)s.serial : "N/A");
    printf("  USB Link      : %s%s%s\n", s.usb_link == 1 ? warn_on() : "",
           s.usb_link == 2 ? "high speed" : s.usb_link == 1 ? "FULL SPEED (no audio: use a USB 2.0 port)" : "not known",
           s.usb_link == 1 ? warn_off() : "");
    /* The box's two USB ports: which one this Mac is on, and whether a computer is on the other. */
    printf("  USB Port      : %s\n", port_name(s.port_a));
    printf("  Other Port    : %s%s\n", s.port_b ? "a computer is connected on " : "no computer",
           s.port_b ? port_name(s.port_b) : "");
    for (int k = 0; k < SL4_DECKS; k++)
        printf("  Deck %d        : %s\n", k + 1, s.thru[k] ? "ANALOG THRU" : "USB AUDIO");
    printf("  Note 0x60     : %s\n", s.note60 == 1 ? "on" : s.note60 == 0 ? "off" : "not known");
    printf("  Captured Frms : %llu\n", s.cap_frames);
    printf("  Playback Frms : %llu\n", s.play_frames);
    if (s.in_safety_us) {
        printf("  Input Safety  : %g ms\n", s.in_safety_us / 1000.0);
        printf("  Early Read    : %s\n", s.early_read == 1 ? "working" : s.early_read == 2 ? "NOT WORKING (use an input safety offset of 8 ms)" : "not judged yet");
        printf("  Input Dropouts: %llu\n", s.in_dropouts);
        printf("  USB Hubs      : %u%s\n", s.hub_depth, s.hub_depth ? "" : " (connected directly)");
    }
    printf("==================================================\n");
}

static int usage(void) {
    printf("Usage: sl4panel [status | usb [1-4] | thru [1-4] | rate | safety [ms] | watch [seconds] |\n"
           "                 stream [seconds] [1-4|aux]]\n");
    return 2;
}

/* This process's reports queued by the driver since its last read ('sl4q'), or NULL. The first read
   registers this process and returns nothing: its queue starts then. */
static CFDataRef read_reports(AudioObjectID dev) {
    AudioObjectPropertyAddress a = { kSL4PropUnsolQueue, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    CFDataRef d = NULL;
    UInt32 sz = sizeof d;
    if (AudioObjectGetPropertyData(dev, &a, 0, NULL, &sz, &d) != noErr) return NULL;
    return d;
}

/* One report from the box, on one line: the time, its bytes, and what it says. Notes the SL 4 isn't
   known to send are marked, so a new one (a switch, say) stands out. */
static void print_report(const uint8_t *b) {
    struct timeval tv; gettimeofday(&tv, NULL);
    char ts[16]; strftime(ts, sizeof ts, "%H:%M:%S", localtime(&tv.tv_sec));
    uint8_t len = b[5] > SL4_REPORT - 6 ? SL4_REPORT - 6 : b[5];
    char hex[3 * 24 + 1] = ""; int o = 0;
    for (int i = 0; i < 6 + len && i < 24; i++) o += snprintf(hex + o, sizeof hex - o, "%02X ", b[i]);
    printf("%s.%03d  %-48s ", ts, (int)(tv.tv_usec / 1000), hex);
    switch (b[0]) {
        case 0x40:
            for (uint8_t i = 0; i + 2 < len; i += 3) {
                uint8_t st = b[6 + i], note = b[7 + i], vel = b[8 + i];
                const char *onoff = (st & 0xF0) == 0x90 ? "on" : (st & 0xF0) == 0x80 ? "off" : "?";
                if (note >= SL4_NOTE_THRU_DECK1 && note < SL4_NOTE_THRU_DECK1 + SL4_DECKS)
                    printf("note %02X %s (deck %d %s)  ", note, onoff, note - SL4_NOTE_THRU_DECK1 + 1,
                           (st & 0xF0) == 0x90 ? "thru" : "USB audio");
                else if (note == 0x60)
                    printf("note 60 %s (input P0.20)  ", onoff);
                else
                    printf("%sstatus %02X note %02X velocity %02X: NOT A KNOWN SL 4 NOTE%s  ", warn_on(), st, note, vel, warn_off());
            }
            printf("\n");
            break;
        case 0x43: printf("bridge packet from the other port's computer, %u bytes\n", len); break;
        case 0x46: printf("the other port's computer left\n"); break;
        case 0x49: printf("a computer came on the other port\n"); break;
        case 0x4B: printf("sample rate changed: %u Hz\n", (unsigned)b[5] << 16 | (unsigned)b[6] << 8 | b[7]); break;
        default:   printf("%sreport type %02X: NOT A KNOWN SL 4 REPORT%s\n", warn_on(), b[0], warn_off()); break;
    }
    fflush(stdout);
}

/* "watch [seconds]": ask the box for its state dump (F0 17 04 F7, the decks' thru and note 0x60), then
   print every report it sends, as it arrives. Read-only apart from the dump request, which changes
   nothing on the box. The driver passes on report types 0x40, 0x43, 0x46, 0x49 and 0x4B, and every
   note in a 0x40; a report of another type is dropped before it reaches here. */
static int watch(AudioObjectID dev, double secs) {
    CFDataRef first = read_reports(dev);   /* registers this process: its queue starts now */
    if (first) CFRelease(first);
    printf("Watching the SL 4's reports for %.0f s (Ctrl-C to stop). First, its state dump:\n", secs);
    fflush(stdout);
    uint8_t req[SL4_REPORT] = { SL4_CMD_HIDI }, reply[SL4_REPORT];
    req[5] = 4; req[6] = 0xF0; req[7] = 0x17; req[8] = 0x04; req[9] = 0xF7;
    if (!sl4h_command(dev, req, reply)) printf("(the box did not take the state dump request)\n");
    for (double t = 0; t < secs; t += 0.01) {
        CFDataRef d = read_reports(dev);
        if (d) {
            const uint8_t *p = CFDataGetBytePtr(d);
            for (CFIndex i = 0; i + SL4_REPORT <= CFDataGetLength(d); i += SL4_REPORT) print_report(p + i);
            CFRelease(d);
        }
        usleep(10000);
    }
    return 0;
}

/* ---- "stream": a stream through the driver, for a test (the community test kit, docs/COMMUNITY-TESTING.md).
   Plays silence, or a quiet tone (440 Hz at -30 dBFS) on one output pair, and prints each input pair's peak
   once a second, so a cut-short run still shows what it saw (docs/TEST-DESIGN.md, goal 8). It takes the
   device's rate once, at the start: if the rate changes or the box goes away, it stops and says so, exit
   status 3 (goal 11). */
#define STREAM_TONE_HZ     440.0
#define STREAM_TONE_DBFS   (-30.0)
#define STREAM_MAX_CH      16
static _Atomic uint32_t g_peak_bits[STREAM_MAX_CH];   /* each input channel's peak since the last print, as float bits */
static int g_tone_ch = -1;                            /* the tone's first channel (0-based), -1 for silence */
static double g_tone_phase, g_tone_step;
static float g_tone_amp;
static _Atomic int g_stream_change;                   /* 1 the rate changed, 2 the device went away */
static volatile sig_atomic_t g_stream_stop;

static void stream_note_peak(int ch, float v) {
    uint32_t nb, cur;
    memcpy(&nb, &v, sizeof nb);
    cur = atomic_load_explicit(&g_peak_bits[ch], memory_order_relaxed);
    while (nb > cur && !atomic_compare_exchange_weak_explicit(&g_peak_bits[ch], &cur, nb,
                                                              memory_order_relaxed, memory_order_relaxed)) {}
}

static OSStatus stream_io(AudioObjectID d, const AudioTimeStamp *now, const AudioBufferList *in,
                          const AudioTimeStamp *in_time, AudioBufferList *out, const AudioTimeStamp *out_time,
                          void *ctx) {
    (void)d; (void)now; (void)in_time; (void)out_time; (void)ctx;
    int ch0 = 0;
    for (UInt32 i = 0; in && i < in->mNumberBuffers; i++) {
        const AudioBuffer *b = &in->mBuffers[i];
        UInt32 nc = b->mNumberChannels;
        if (nc && b->mData) {
            UInt32 frames = b->mDataByteSize / (nc * (UInt32)sizeof(float));
            const float *x = b->mData;
            for (UInt32 c = 0; c < nc && ch0 + (int)c < STREAM_MAX_CH; c++) {
                float pk = 0;
                for (UInt32 f = 0; f < frames; f++) {
                    float v = fabsf(x[f * nc + c]);
                    if (!(v <= pk)) pk = v;   /* a NaN is kept, to show */
                }
                stream_note_peak(ch0 + (int)c, pk);
            }
        }
        ch0 += (int)nc;
    }
    ch0 = 0;
    double phase = g_tone_phase;
    for (UInt32 i = 0; out && i < out->mNumberBuffers; i++) {
        AudioBuffer *b = &out->mBuffers[i];
        UInt32 nc = b->mNumberChannels;
        if (!nc || !b->mData) { ch0 += (int)nc; continue; }
        UInt32 frames = b->mDataByteSize / (nc * (UInt32)sizeof(float));
        float *y = b->mData;
        memset(y, 0, b->mDataByteSize);
        phase = g_tone_phase;
        for (UInt32 f = 0; f < frames; f++) {
            float v = g_tone_amp * (float)sin(phase);
            phase += g_tone_step;
            if (phase > 2 * M_PI) phase -= 2 * M_PI;
            for (int c = g_tone_ch; g_tone_ch >= 0 && c < g_tone_ch + 2; c++)
                if (c >= ch0 && c < ch0 + (int)nc) y[f * nc + (UInt32)(c - ch0)] = v;
        }
        ch0 += (int)nc;
    }
    g_tone_phase = phase;
    return noErr;
}

static OSStatus stream_listen(AudioObjectID d, UInt32 n, const AudioObjectPropertyAddress *a, void *ctx) {
    (void)d; (void)ctx;
    for (UInt32 i = 0; i < n; i++) {
        if (a[i].mSelector == kAudioDevicePropertyNominalSampleRate) atomic_store(&g_stream_change, 1);
        if (a[i].mSelector == kAudioDevicePropertyDeviceIsAlive) atomic_store(&g_stream_change, 2);
    }
    return noErr;
}

static void stream_on_signal(int sig) { (void)sig; g_stream_stop = 1; }

static double stream_rate(AudioObjectID dev) {
    AudioObjectPropertyAddress a = { kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal,
                                     kAudioObjectPropertyElementMain };
    Float64 hz = 0;
    UInt32 sz = sizeof hz;
    return AudioObjectGetPropertyData(dev, &a, 0, NULL, &sz, &hz) == noErr ? hz : 0;
}

/* The pair's printed name: 1-4 for decks 1-4 (channels 1-8), AUX for channels 9-10. */
static const char *pair_name(int pair) {
    static const char *names[] = { "1", "2", "3", "4", "AUX" };
    return pair >= 0 && pair < 5 ? names[pair] : "?";
}

static int stream(AudioObjectID dev, double secs, int pair) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    double hz = stream_rate(dev);
    if (hz <= 0) { printf("Error: could not read the device's sample rate.\n"); return 1; }
    g_tone_ch = pair >= 0 ? pair * 2 : -1;
    g_tone_amp = (float)pow(10.0, STREAM_TONE_DBFS / 20.0);
    g_tone_step = 2 * M_PI * STREAM_TONE_HZ / hz;
    AudioObjectPropertyAddress ar = { kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal,
                                      kAudioObjectPropertyElementMain };
    AudioObjectPropertyAddress aa = { kAudioDevicePropertyDeviceIsAlive, kAudioObjectPropertyScopeGlobal,
                                      kAudioObjectPropertyElementMain };
    AudioObjectAddPropertyListener(dev, &ar, stream_listen, NULL);
    AudioObjectAddPropertyListener(dev, &aa, stream_listen, NULL);
    AudioDeviceIOProcID proc = NULL;
    if (AudioDeviceCreateIOProcID(dev, stream_io, NULL, &proc) != noErr || AudioDeviceStart(dev, proc) != noErr) {
        printf("Error: could not start a stream on the SL 4.\n");
        if (proc) AudioDeviceDestroyIOProcID(dev, proc);
        return 1;
    }
    signal(SIGINT, stream_on_signal);
    signal(SIGTERM, stream_on_signal);
    if (pair >= 0)
        printf("Streaming for %g s at %.0f Hz: a quiet tone (%.0f Hz, %.0f dBFS) on output %s; each input's peak every second.\n",
               secs, hz, STREAM_TONE_HZ, STREAM_TONE_DBFS, pair_name(pair));
    else
        printf("Streaming silence for %g s at %.0f Hz; each input's peak every second.\n", secs, hz);
    int rc = 0;
    struct timeval t0, t;
    gettimeofday(&t0, NULL);
    for (int tick = 1; ; tick++) {
        double elapsed;
        do {
            usleep(20000);
            gettimeofday(&t, NULL);
            elapsed = (double)(t.tv_sec - t0.tv_sec) + (t.tv_usec - t0.tv_usec) / 1e6;
        } while (elapsed < tick && elapsed < secs && !g_stream_stop && !atomic_load(&g_stream_change));
        int change = atomic_load(&g_stream_change);
        if (change == 1) {
            printf("Stopped at %.1f s: the SL 4's sample rate changed (it was %.0f Hz, now %.0f Hz). Run it again.\n",
                   elapsed, hz, stream_rate(dev));
            rc = 3; break;
        }
        if (change == 2) { printf("Stopped at %.1f s: the SL 4 went away.\n", elapsed); rc = 3; break; }
        char line[256];
        int o = snprintf(line, sizeof line, "%4.0f s  inputs (dBFS):", elapsed);
        for (int p = 0; p < 5; p++) {
            float pk = 0;
            for (int c = p * 2; c < p * 2 + 2; c++) {
                uint32_t nb = atomic_exchange(&g_peak_bits[c], 0);
                float v;
                memcpy(&v, &nb, sizeof v);
                if (!(v <= pk)) pk = v;
            }
            if (isnan(pk))      o += snprintf(line + o, sizeof line - o, "  %s NaN", pair_name(p));
            else if (pk <= 0)   o += snprintf(line + o, sizeof line - o, "  %s silent", pair_name(p));
            else                o += snprintf(line + o, sizeof line - o, "  %s %.1f", pair_name(p), 20 * log10(pk));
        }
        printf("%s\n", line);
        if (g_stream_stop) { printf("Stopped at %.1f s (interrupted).\n", elapsed); rc = 130; break; }
        if (elapsed >= secs) break;
    }
    AudioDeviceStop(dev, proc);
    AudioDeviceDestroyIOProcID(dev, proc);
    AudioObjectRemovePropertyListener(dev, &ar, stream_listen, NULL);
    AudioObjectRemovePropertyListener(dev, &aa, stream_listen, NULL);
    return rc;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc >= 2 && (strcmp(argv[1], "--version") == 0 || strcmp(argv[1], "-v") == 0)) {
            printf("sl4panel %s\n", SL4_VERSION);
            return 0;
        }
        /* Find the driver's device; without it, say whether a box is attached at all. */
        AudioObjectID dev = sl4h_find_device();
        if (dev == kAudioObjectUnknown) {
            bool boot_mode = false;
            if (!sl4_on_usb(&boot_mode))
                printf("No SL 4 connected.\n");
            else if (boot_mode)
                printf("The SL 4 is in its firmware updater: it passes no audio until its firmware is written again.\n");
            else
                printf("Error: an SL 4 is connected, but the SL 4 CoreAudio driver is not loaded in coreaudiod.\n");
            return 1;
        }
        /* No command, or "status": print the status. */
        if (argc < 2 || strcmp(argv[1], "status") == 0) {
            print_status(dev);
            return 0;
        }
        if (strcmp(argv[1], "usb") == 0 || strcmp(argv[1], "thru") == 0) {
            /* "usb" / "thru" [deck]: each deck's (or one deck's) thru, notes 0x5C-0x5F. */
            int only = argc >= 3 ? deck_index(argv[2]) : -1;
            if (argc >= 3 && only < 0) return usage();
            bool thru = strcmp(argv[1], "thru") == 0;
            for (int k = 0; k < SL4_DECKS; k++) {
                if (only >= 0 && k != only) continue;
                if (!set_thru(dev, k, thru)) { printf("Error: the box did not take the command.\n"); return 1; }
                printf("Deck %d: %s\n", k + 1, thru ? "analog thru" : "USB audio");
            }
        } else if (strcmp(argv[1], "rate") == 0 || strcmp(argv[1], "sr") == 0) {
            /* "rate": show it. The SL 4 chooses its rate itself; the driver follows it. */
            SL4StatusPacket s;
            uint32_t hz = 0;
            if (!sl4h_rate(dev, &hz) && read_status(dev, &s)) hz = s.box_rate;
            printf("Sample rate: %s. The rate is chosen on the SL 4 (48 or 96 kHz); the computer cannot set it.\n", rate_name(hz));
            if (argc >= 3) return 1;
        } else if (strcmp(argv[1], "watch") == 0) {
            /* "watch [seconds]": the box's reports as they arrive. */
            double secs = argc >= 3 ? atof(argv[2]) : 60;
            if (secs <= 0) return usage();
            return watch(dev, secs);
        } else if (strcmp(argv[1], "stream") == 0) {
            /* "stream [seconds] [1-4|aux]": silence, or a quiet tone on one output, with the inputs' peaks. */
            double secs = argc >= 3 ? atof(argv[2]) : 10;
            int pair = -1;
            if (argc >= 4) {
                pair = strcasecmp(argv[3], "aux") == 0 ? 4 : deck_index(argv[3]);
                if (pair < 0) return usage();
            }
            if (secs <= 0 || secs > 3600 || argc > 4) return usage();
            return stream(dev, secs, pair);
        } else if (strcmp(argv[1], "safety") == 0) {
            /* "safety [ms]": the input safety offset setting. The driver takes it only with nothing
               streaming, and sets the device up again with it (about half a second). */
            AudioObjectPropertyAddress a = { kSL4PropInSafety, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
            if (argc >= 3) {
                int us = (int)lround(atof(argv[2]) * 1000.0);
                CFNumberRef n = CFNumberCreate(NULL, kCFNumberIntType, &us);
                OSStatus e = AudioObjectSetPropertyData(dev, &a, 0, NULL, sizeof n, &n);
                CFRelease(n);
                if (e) {
                    printf("Refused (error %d): the setting must be 0.5 to 20 ms, with nothing streaming.\n", (int)e);
                    return 1;
                }
                printf("Input safety offset setting: %g ms.\n", us / 1000.0);
            } else {
                CFNumberRef n = NULL;
                UInt32 sz = sizeof n;
                int us = 0;
                if (AudioObjectGetPropertyData(dev, &a, 0, NULL, &sz, &n) || !n) {
                    printf("This driver has no input safety offset setting.\n");
                    return 1;
                }
                CFNumberGetValue(n, kCFNumberIntType, &us);
                CFRelease(n);
                printf("Input safety offset setting: %g ms.\n", us / 1000.0);
            }
        } else {
            return usage();
        }
    }
    return 0;
}
