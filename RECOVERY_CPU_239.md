# TikiDownload 2.3.9 — Recovery Guard + UI CPU

## Recovery
- Sparse recovery: reuse any individually completed `.partN` range with exact expected byte length and the matching persisted ETag/URL/total/count manifest.
- Rebuild the original range layout and schedule only missing segments.
- 429 retries no longer fail the entire download after six attempts; only the refused range is retried with bounded fallback backoff, while healthy ranges continue. `Retry-After` remains authoritative.
- Recovery diagnostics report reusable segment count.
- Persist completed-range boundaries and periodic metadata checkpoints.

## CPU/UI
- Throttle per-download aggregate UI publications from 2.5 Hz to 1 Hz.
- Cache completed-segment byte totals rather than stat every completed file on each progress callback.

## Validation
- Swift frontend parse: passed.
- SmartHTTP native test: passed.
- Direct upload stream test: passed.
- Full Xcode build/device validation: pending; requires macOS Xcode and the user's local dependency caches.

The supplied CPU `.ips` is for v1.7.28 (1728), not v2.3.8, so it cannot establish the CPU profile of the current release.


## TikiArchive 2.4.0
La extracción de partes numeradas usa `archive_read_open_filenames` sobre los originales y evita el ensamblado temporal completo. El puente C registra todos los formatos/filtros compilados, cuenta bytes con uint64 y verifica espacio acumulado con reserva de 512 MiB.
