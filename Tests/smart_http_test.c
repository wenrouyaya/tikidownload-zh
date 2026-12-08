#include "../TikiDownload/SmartHTTP.h"
#include <assert.h>
#include <stdio.h>

#define MiB (1024LL * 1024)
static void point(TDHTTPPolicy *p, double t, int64_t bytes, int active, int pending, bool adaptive) {
    TDHTTPPolicyStep(p, t, bytes, active, pending, adaptive);
}

int main(void) {
    assert(TDHTTPPartitionCount(16 * 1024 * MiB, 16, true) == 64);
    assert(TDHTTPPartitionCount(16 * 1024 * MiB, 16, false) == 16);
    assert(TDHTTPPartitionCount(60 * MiB, 15, true) == 15);
    assert(TDHTTPPartitionCount(16 * 1024 * MiB, 1, true) == 1);

    // A server/session that only keeps 8 of 16 scheduled requests in flight
    // must still be measured; the previous active == target gate never sampled.
    TDHTTPPolicy p = TDHTTPPolicyMake(16, 16, 0);
    point(&p, 0, 0, 8, 64, true);
    point(&p, 10, 200 * MiB, 8, 64, true); // too short
    assert(p.target == 16);
    point(&p, 20, 400 * MiB, 8, 64, true); // 20 MiB/s, accepts measurement and probes 8
    assert(p.target == 8 && p.trialFrom == 16 && p.bestTarget == 16);

    // Candidate 8 remains stable and is measured over 20 seconds.
    point(&p, 21, 400 * MiB, 8, 64, true);
    point(&p, 41, 792 * MiB, 8, 64, true); // 19.6 MiB/s, within 5%
    assert(p.target == 8 && p.bestTarget == 8);

    // A 4-thread candidate that loses materially is rejected against the
    // global best, rather than cascading down to 2 or 1.
    point(&p, 42, 792 * MiB, 8, 64, true);
    point(&p, 62, 1184 * MiB, 8, 64, true);
    point(&p, 82, 1576 * MiB, 8, 64, true);
    point(&p, 102, 1968 * MiB, 8, 64, true);
    point(&p, 122, 2360 * MiB, 8, 64, true); // probe 4 after cooldown
    assert(p.target == 4 && p.trialFrom == 8);
    point(&p, 123, 2360 * MiB, 4, 64, true);
    point(&p, 143, 2530 * MiB, 4, 64, true); // 8.5 MiB/s
    assert(p.target == 8 && p.bestTarget == 8);

    // If in-flight count changes slightly (8 -> 7), keep measuring.
    p = TDHTTPPolicyMake(16, 16, 0);
    point(&p, 0, 0, 8, 64, true);
    point(&p, 20, 400 * MiB, 7, 64, true);
    assert(p.target == 8); // 8 target may be probed after this stable sample.

    // A large change in effective concurrency restarts the measurement window.
    p = TDHTTPPolicyMake(16, 16, 0);
    point(&p, 0, 0, 8, 64, true);
    point(&p, 10, 100 * MiB, 3, 64, true); // material change; restart
    assert(p.target == 16);
    point(&p, 30, 300 * MiB, 3, 64, true);
    assert(p.target == 8 || p.target == 16);

    // Do not measure while old requests are draining above the new target.
    p = TDHTTPPolicyMake(16, 16, 0);
    p.target = 8;
    p.trialFrom = 16;
    point(&p, 0, 0, 16, 64, true);
    assert(!p.sampling);

    // HTTP 429 backs off one level and probes upward only after cooldown.
    p = TDHTTPPolicyMake(16, 16, 0);
    TDHTTPPolicyRateLimit(&p, 0, 1);
    assert(p.target == 8 && p.bestTarget == 8 && p.nextProbe == 31);
    point(&p, 1, 0, 8, 64, true);
    point(&p, 21, 160 * MiB, 8, 64, true);
    assert(p.target == 8);

    // Server ceiling clamps the winner safely.
    TDHTTPPolicyLimit(&p, 1, 22);
    assert(p.maximum == 1 && p.target == 1 && p.bestTarget == 1);

    puts("SmartHTTP: OK — partial in-flight sampling, stable windows, global-best guard and 429 backoff");
    return 0;
}
