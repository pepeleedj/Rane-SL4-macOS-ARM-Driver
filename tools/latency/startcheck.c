// startcheck <device-name-substring> <ch> [runs]
// Stale audio at stream start: plays a 440 Hz tone on output <ch> for half a second, stops, then starts
// a new stream that plays silence and records input <ch> for 0.3 s, and counts the recorded frames that
// carry signal. With a loopback cable from that output to that input, any signal in the second stream
// is the first stream's audio that the box sent again when capture restarted. Repeats [runs] times
// (default 10). Exit status 0 = no signal in any run; 1 = signal, or the test couldn't run (the channel
// isn't an input, IO didn't start, too little was recorded, or the tone didn't reach the input: no
// loopback on that channel), with the reason in the RESULT line.
#include <CoreAudio/CoreAudio.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "common.h"

#define REC_MAX 96000
#define SIGNAL      0.001f   // a recorded frame above this carries signal
#define TONE_HEARD  0.05f    // the tone (0.4 peak) through the loopback reaches well above this
static int g_ch;                 // 0-based channel
static double g_sr = 48000, g_phase;
static float g_rec[REC_MAX];
static size_t g_n;
static float g_tone_peak;        // the input's peak while the tone plays
static int g_tone;               // 1: play the tone, 0: play silence and record

static OSStatus proc(AudioObjectID d, const AudioTimeStamp *now, const AudioBufferList *in, const AudioTimeStamp *it,
                     AudioBufferList *out, const AudioTimeStamp *ot, void *ctx) {
    // Output: the tone on the chosen channel, or silence.
    for (UInt32 b = 0; out && b < out->mNumberBuffers; b++) {
        AudioBuffer *ab = &out->mBuffers[b];
        UInt32 nch = ab->mNumberChannels, frames = ab->mDataByteSize / (nch * sizeof(float));
        float *p = ab->mData;
        memset(p, 0, ab->mDataByteSize);
        if (b == 0 && g_tone && (UInt32)g_ch < nch)
            for (UInt32 f = 0; f < frames; f++) {
                p[f * nch + g_ch] = 0.4f * (float)sin(g_phase);
                g_phase = fmod(g_phase + 2 * M_PI * 440.0 / g_sr, 2 * M_PI);
            }
    }
    // Input: the chosen channel, recorded in the silent stream, its peak taken in the tone's.
    if (in && in->mNumberBuffers) {
        const AudioBuffer *ab = &in->mBuffers[0];
        UInt32 nch = ab->mNumberChannels, frames = ab->mDataByteSize / (nch * sizeof(float));
        const float *p = ab->mData;
        if ((UInt32)g_ch < nch)
            for (UInt32 f = 0; f < frames; f++) {
                float v = p[f * nch + g_ch];
                if (g_tone) { if (fabsf(v) > g_tone_peak) g_tone_peak = fabsf(v); }
                else if (g_n < REC_MAX) g_rec[g_n++] = v;
            }
    }
    return 0;
}

// One stream from cold: start IO, run for `seconds`, stop. Non-zero if IO didn't start.
static OSStatus stream(AudioObjectID d, double seconds) {
    AudioDeviceIOProcID id = NULL;
    OSStatus err = AudioDeviceCreateIOProcID(d, proc, NULL, &id);
    if (err) return err;
    err = AudioDeviceStart(d, id);
    if (!err) {
        usleep((useconds_t)(seconds * 1e6));
        AudioDeviceStop(d, id);
    }
    AudioDeviceDestroyIOProcID(d, id);
    return err;
}

// The channels of the device's first input stream, as the IO proc sees them.
static UInt32 input_channels(AudioObjectID d) {
    AudioObjectPropertyAddress a = { kAudioDevicePropertyStreamConfiguration, kAudioObjectPropertyScopeInput, kAudioObjectPropertyElementMain };
    UInt32 sz = 0;
    if (AudioObjectGetPropertyDataSize(d, &a, 0, NULL, &sz) || sz < sizeof(AudioBufferList)) return 0;
    AudioBufferList *bl = malloc(sz);
    UInt32 n = 0;
    if (!AudioObjectGetPropertyData(d, &a, 0, NULL, &sz, bl) && bl->mNumberBuffers) n = bl->mBuffers[0].mNumberChannels;
    free(bl);
    return n;
}

int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr, "usage: startcheck <device> <ch> [runs]\n"); return 2; }
    AudioObjectID d = find(argv[1]);
    if (!d) { printf("RESULT: FAILED: device \"%s\" not found\n", argv[1]); return 1; }
    stop_if_device_changes(d, "startcheck");   // a replug or a rate change stops it (common.h)
    setvbuf(stdout, NULL, _IOLBF, 0);   // each run's line as it ends, even through a pipe
    g_ch = atoi(argv[2]) - 1;
    int runs = argc > 3 ? atoi(argv[3]) : 10, bad = 0;
    if (runs < 1) runs = 1;
    // The channel must be one of the device's inputs (and outputs: the tone goes to the same number).
    UInt32 nin = input_channels(d);
    if (g_ch < 0 || (UInt32)g_ch >= nin) {
        printf("RESULT: FAILED: channel \"%s\" is not one of the device's %u inputs\n", argv[2], nin);
        return 1;
    }
    AudioObjectPropertyAddress ra = { kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    UInt32 s = sizeof g_sr; AudioObjectGetPropertyData(d, &ra, 0, NULL, &s, &g_sr);
    size_t min_frames = (size_t)(0.2 * g_sr);
    printf("%d runs at %.0f Hz, channel %d: a tone, then a silent stream recorded\n", runs, g_sr, g_ch + 1);
    for (int r = 1; r <= runs; r++) {
        // A stream that ends with the tone playing; the tone must reach the input, or nothing is tested.
        g_tone = 1; g_tone_peak = 0;
        OSStatus err = stream(d, 0.5);
        if (err) { printf("RESULT: FAILED: IO didn't start (error %d)\n", (int)err); return 1; }
        if (g_tone_peak < TONE_HEARD) {
            printf("RESULT: FAILED: the tone didn't reach input %d (peak %.4f): is the loopback cable on that channel?\n",
                   g_ch + 1, g_tone_peak);
            return 1;
        }
        // Then a new stream that records; it must have recorded most of its 0.3 s.
        g_tone = 0; g_n = 0;
        err = stream(d, 0.3);
        if (err) { printf("RESULT: FAILED: IO didn't start (error %d)\n", (int)err); return 1; }
        if (g_n < min_frames) {
            printf("RESULT: FAILED: the silent stream recorded only %zu frames\n", g_n);
            return 1;
        }
        // Frames of the second stream that carry signal.
        int cnt = 0, first = -1; float pk = 0;
        for (size_t i = 0; i < g_n; i++)
            if (fabsf(g_rec[i]) > SIGNAL) { if (first < 0) first = (int)i; cnt++; if (fabsf(g_rec[i]) > pk) pk = fabsf(g_rec[i]); }
        if (cnt) bad++;
        printf("  run %d: tone peak %.3f; %zu frames recorded, %d with signal", r, g_tone_peak, g_n, cnt);
        if (cnt) printf(" (from frame %d, peak %.3f)", first, pk);
        printf("\n");
    }
    printf("RESULT: %d of %d silent streams started with audio from the stream before\n", bad, runs);
    return bad ? 1 : 0;
}
