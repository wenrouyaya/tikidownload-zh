# TikiDownload 2.3.5 — Smart Turbo Active-Window Fix

## Why
A download could show fewer in-flight requests than the configured target (for example, 8 active / target 16). The previous policy sampled only when `active == target`, so it repeatedly reset its measurement and could fail to learn from the effective concurrency.

## Changes
- Measure while `0 < active <= target`.
- Wait only when old requests are still draining above a newly reduced target.
- Track the in-flight count during each sample and restart only after a material change.
- Use 20-second throughput windows for Smart Turbo decisions.
- Smooth the displayed transfer speed with a 10-second rolling window.
- Clarify UI copy: active requests versus target ceiling.

## Preserved
- Start at up to 16 threads.
- Global-best comparison and progressive probing.
- HTTP 429 backoff and per-range retries.
- GoFile, Buzzheavier and DropDrive upload flows.
- Direct Upload for DropDrive.
- Storage Guard, pause/resume and recovery.
- Existing local dependencies and bundle identifiers.

## Validation
- Native SmartHTTP C tests compile with `-Wall -Wextra -Werror`.
- SmartHTTP tests pass, including partial in-flight sampling and global-best guard.
- ZIP integrity verified.
- Xcode build and real iPhone/server throughput tests remain pending.
