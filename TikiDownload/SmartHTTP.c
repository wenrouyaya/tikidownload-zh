#include "SmartHTTP.h"

static int32_t min32(int32_t a, int32_t b) { return a < b ? a : b; }
static int32_t max32(int32_t a, int32_t b) { return a > b ? a : b; }

int32_t TDHTTPPartitionCount(int64_t total, int32_t initial, bool adaptive) {
    if (!adaptive || initial <= 1 || total <= 0) return initial;
    const int64_t chunk = 128LL * 1024 * 1024;
    // Keep a bounded backlog so the scheduler can adapt concurrency without
    // changing the byte layout or discarding completed ranges.
    int64_t count = total / chunk + (total % chunk != 0);
    return max32(initial, (int32_t)(count > 64 ? 64 : count));
}

TDHTTPPolicy TDHTTPPolicyMake(int32_t maximum, int32_t preferred, double now) {
    TDHTTPPolicy p = {0};
    p.maximum = max32(1, min32(16, maximum));
    p.target = p.maximum;                 // Every new automatic transfer starts at 16.
    p.preferred = min32(p.maximum, max32(1, preferred));
    p.bestTarget = p.maximum;
    p.direction = -1;                    // Probe fewer streams first, but never at cumulative loss.
    p.nextProbe = now;
    p.bestSampleTime = now;
    return p;
}

void TDHTTPPolicyResetSample(TDHTTPPolicy *p) {
    p->sampling = false;
    p->sampleActive = 0;
}

void TDHTTPPolicyLimit(TDHTTPPolicy *p, int32_t maximum, double now) {
    maximum = max32(1, min32(16, maximum));
    if (p->maximum == maximum) return;
    bool raised = maximum > p->maximum;
    p->maximum = maximum;
    p->target = min32(p->target, maximum);
    p->bestTarget = min32(p->bestTarget, maximum);
    p->preferred = min32(p->preferred, maximum);
    p->trialFrom = 0;
    p->bestSpeed = 0;
    p->bestSampleTime = now;
    p->learned = 0;
    p->direction = raised ? 1 : -1;
    if (p->nextProbe < now) p->nextProbe = now;
    TDHTTPPolicyResetSample(p);
}

void TDHTTPPolicyRateLimit(TDHTTPPolicy *p, double now, double retryDelay) {
    p->target = max32(1, p->target / 2);
    p->bestTarget = p->target;
    p->preferred = p->target;
    p->bestSpeed = 0;
    p->bestSampleTime = now;
    p->trialFrom = 0;
    p->learned = p->target;
    p->direction = 1; // Once the origin recovers, test one step upward at a time.
    p->nextProbe = now + retryDelay + 30.0;
    TDHTTPPolicyResetSample(p);
}

void TDHTTPPolicyStep(TDHTTPPolicy *p, double now, int64_t bytes,
                      int32_t active, int32_t pending, bool adaptive) {
    // Do not tune the natural tail, or compare a candidate while the old
    // concurrency level is still draining.
    if (pending <= p->target || (p->trialFrom && pending <= p->trialFrom)) {
        if (p->trialFrom) {
            p->target = min32(p->bestTarget, p->maximum);
            p->trialFrom = 0;
        }
        TDHTTPPolicyResetSample(p);
        return;
    }
    // URLSession can temporarily have fewer requests in flight than the
    // configured ceiling (for example while individual ranges retry). Those
    // periods are still useful measurements. Only wait while old requests are
    // draining above a newly lowered target.
    if (active <= 0 || active > p->target) {
        TDHTTPPolicyResetSample(p);
        return;
    }
    if (!p->sampling || bytes < p->sampleBytes || now < p->sampleTime ||
        now - p->sampleTime > 45.0) {
        p->sampling = true;
        p->sampleTime = now;
        p->sampleBytes = bytes;
        p->sampleActive = active;
        return;
    }
    // Ignore short-lived changes in the in-flight request count, but restart
    // the window if the effective concurrency changes materially.
    int32_t activeDelta = active - p->sampleActive;
    if (activeDelta < 0) activeDelta = -activeDelta;
    int32_t allowedDelta = max32(1, p->sampleActive / 3);
    if (activeDelta > allowedDelta) {
        p->sampleTime = now;
        p->sampleBytes = bytes;
        p->sampleActive = active;
        return;
    }
    double elapsed = now - p->sampleTime;
    if (elapsed < 20.0) return;
    double speed = (double)(bytes - p->sampleBytes) / elapsed;
    p->sampleTime = now;
    p->sampleBytes = bytes;
    p->sampleActive = active;
    if (speed <= 0) return;

    if (p->trialFrom) {
        const int32_t candidate = p->target;
        const bool lower = candidate < p->trialFrom;
        if (p->bestSpeed <= 0) p->bestSpeed = p->baseline > 0 ? p->baseline : speed;

        // Compare every candidate with the best measured configuration, not
        // with the immediately previous candidate. This prevents 16->8->4->2->1
        // from accumulating small losses until a single stream crawls.
        const double required = lower ? 0.95 : 1.03;
        const bool keep = speed >= p->bestSpeed * required;
        if (keep) {
            if (speed > p->bestSpeed * 1.03 || p->bestSpeed <= 0) {
                p->bestSpeed = speed;
                p->bestSampleTime = now;
            }
            p->bestTarget = candidate;
            p->preferred = candidate;
            p->learned = candidate;
            p->direction = lower ? -1 : 1;
            p->nextProbe = now + 25.0;
        } else {
            p->target = min32(p->bestTarget, p->maximum);
            p->preferred = p->bestTarget;
            // Alternate exploration after a failed probe: if fewer streams lost,
            // test the next higher level later; if more streams lost, test lower.
            p->direction = lower ? 1 : -1;
            p->nextProbe = now + 60.0;
        }
        p->trialFrom = 0;
        TDHTTPPolicyResetSample(p);
        return;
    }

    if (p->bestSpeed <= 0) {
        p->bestSpeed = speed;
        p->bestTarget = p->target;
        p->preferred = p->target;
        p->bestSampleTime = now;
    } else if (p->target == p->bestTarget) {
        // Follow sustained changes in the network, but do not let one short dip
        // rewrite the best baseline. Refresh after a full minute at the winner.
        if (speed > p->bestSpeed * 1.03) {
            p->bestSpeed = speed;
            p->bestSampleTime = now;
        } else if (now - p->bestSampleTime >= 60.0) {
            p->bestSpeed = speed;
            p->bestSampleTime = now;
        }
    }

    if (now < p->nextProbe) return;
    if (!adaptive) {
        // Manual selection is a ceiling. After a rate limit, cautiously test
        // the next higher level; the same global-best comparison still applies.
        if (p->target < p->maximum) {
            int32_t candidate = min32(p->maximum, p->target * 2);
            if (candidate > p->target && pending > candidate) {
                p->trialFrom = p->target;
                p->baseline = p->bestSpeed;
                p->target = candidate;
                p->nextProbe = now + 30.0;
                TDHTTPPolicyResetSample(p);
            }
        }
        return;
    }

    int32_t direction = p->direction;
    if (p->preferred < p->target) direction = -1;
    else if (p->preferred > p->target) direction = 1;
    if (p->target == p->maximum) direction = -1;
    if (p->target == 1) direction = 1;

    int32_t candidate = direction < 0 ? max32(1, p->target / 2) :
                                        min32(p->maximum, p->target * 2);
    if (candidate == p->target || pending <= max32(candidate, p->target)) return;
    p->trialFrom = p->target;
    p->baseline = p->bestSpeed > 0 ? p->bestSpeed : speed;
    p->target = candidate;
    TDHTTPPolicyResetSample(p);
}
