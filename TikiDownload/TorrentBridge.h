#ifndef TIKI_TORRENT_BRIDGE_H
#define TIKI_TORRENT_BRIDGE_H
#include <stdint.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct {
    int64_t done, total;
    int32_t down_rate, up_rate, peers, seeds, progress_ppm, state;
} TDTorrentStatus;
// All calls are serialized by the Swift actor. No UI-thread work.
int td_torrent_start(const char *ca_file, char *error, size_t capacity);
int td_torrent_add(const char *id, const char *source, int32_t magnet,
    const char *output, const char *resume_file, int32_t paused, char *error, size_t capacity);
int td_torrent_status(const char *id, TDTorrentStatus *status,
    char *name, size_t name_capacity, char *error, size_t error_capacity);
int td_torrent_pause(const char *id, int32_t pause, char *error, size_t capacity);
int td_torrent_remove(const char *id, char *error, size_t capacity);
void td_torrent_profile(int32_t profile);
void td_torrent_tick(int32_t checkpoint);
#ifdef __cplusplus
}
#endif
#endif
