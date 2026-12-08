#ifndef TIKI_SMART_HTTP_H
#define TIKI_SMART_HTTP_H
#include <stdint.h>
#include <stdbool.h>

// Pure scheduler policy. Time is monotonic seconds, bytes are useful aggregate
// bytes. The caller owns transfers and never cancels a healthy task to probe.
typedef struct {
    int32_t target, maximum, preferred, trialFrom, learned, direction, sampleActive;
    int32_t bestTarget;
    double sampleTime, nextProbe, baseline, bestSpeed, bestSampleTime;
    int64_t sampleBytes;
    bool sampling;
} TDHTTPPolicy;

int32_t TDHTTPPartitionCount(int64_t total, int32_t initial, bool adaptive);
TDHTTPPolicy TDHTTPPolicyMake(int32_t maximum, int32_t preferred, double now);
void TDHTTPPolicyResetSample(TDHTTPPolicy *p);
void TDHTTPPolicyLimit(TDHTTPPolicy *p, int32_t maximum, double now);
void TDHTTPPolicyRateLimit(TDHTTPPolicy *p, double now, double retryDelay);
void TDHTTPPolicyStep(TDHTTPPolicy *p, double now, int64_t bytes,
                      int32_t active, int32_t pending, bool adaptive);
#endif
