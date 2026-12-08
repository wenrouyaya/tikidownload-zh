#ifndef TIKI_ARCHIVE_BRIDGE_H
#define TIKI_ARCHIVE_BRIDGE_H
#include <stddef.h>
#include <stdint.h>
#include "TorrentBridge.h"
#include "SmartHTTP.h"
typedef int (*td_archive_progress)(void *, uint64_t, int);
int td_extract(const char **paths, const char *root, const char *password,
               td_archive_progress progress, void *context, char *error, size_t error_size);
#endif
