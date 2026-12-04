// meters <device> [seconds] [every]
// Reads the SL 4 driver's level meters ('sl4m') ten times a second for the given time (default 1 s)
// and prints the highest peak of each input and output channel, in dB (or "-inf" for silence): one line
// at the end, or with [every] (seconds) one line per interval, each with its time, as the run goes. Ctrl-C
// ends the run early and prints what was read until then. The meters move only while an app is streaming
// through the SL 4.
#include <CoreAudio/CoreAudio.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>
#include "common.h"

#define NCH 10   /* the SL 4's channels each way; 'sl4m' holds the inputs' peaks, then the outputs' */

// One line of peaks in dB: inputs 1-10, then outputs 1-10, after the time if one is given.
static void print_peaks(const float *peak, const char *when) {
    if (when) printf("%s  ", when);
    printf("in");
    for (int c = 0; c < 2 * NCH; c++) {
        if (c == NCH) printf(", out");
        if (peak[c] > 0) printf(" %.1f", 20 * log10f(peak[c]));
        else             printf(" -inf");
    }
    printf(" dB\n");
}

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "usage: meters <device> [seconds] [every]\n"); return 2; }
    AudioObjectID d = find(argv[1]);
    if (!d) { fprintf(stderr, "no device matching \"%s\"\n", argv[1]); return 1; }
    stop_if_device_changes(d, "meters");   // a replug or a rate change stops it (common.h)
    report_as_you_go();                    // line-buffered, and Ctrl-C ends the run early (common.h)
    double secs = argc > 2 ? atof(argv[2]) : 1.0;
    int every = argc > 3 ? (int)lround(atof(argv[3]) * 10) : 0;   // reads per printed line; 0 = one line at the end

    // Read the meters every 100 ms, keeping each channel's highest peak since the last line printed.
    AudioObjectPropertyAddress a = { 'sl4m', kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    float peak[2 * NCH] = { 0 };
    int reads = 0;
    for (int i = 0; i <= (int)(secs * 10) && !g_cut_short; i++) {
        CFDataRef cf = NULL;
        UInt32 sz = sizeof(CFDataRef);   // the property's value is the CFDataRef itself
        if (AudioObjectGetPropertyData(d, &a, 0, NULL, &sz, &cf) || !cf) {
            fprintf(stderr, "the driver has no level meters ('sl4m')\n");
            return 1;
        }
        if (CFDataGetLength(cf) == sizeof peak) {
            const float *v = (const float *)CFDataGetBytePtr(cf);
            for (int c = 0; c < 2 * NCH; c++) if (v[c] > peak[c]) peak[c] = v[c];
        }
        CFRelease(cf);
        reads++;
        // With [every]: this interval's line, with the time, then start the next interval.
        if (every > 0 && reads % every == 0) {
            char ts[16]; time_t now = time(NULL); strftime(ts, sizeof ts, "%H:%M:%S", localtime(&now));
            print_peaks(peak, ts);
            for (int c = 0; c < 2 * NCH; c++) peak[c] = 0;
        }
        usleep(100000);
    }

    // Without [every], or if Ctrl-C ended the run: the peaks read since the last line.
    if (g_cut_short) printf("(cut short: the line below covers the reads until then)\n");
    if (every == 0 || g_cut_short) print_peaks(peak, NULL);
    return 0;
}
