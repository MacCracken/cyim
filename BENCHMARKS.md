# cyim — Performance Benchmarks

Numbers from `cyrius bench tests/perf.bcyr` on x86_64 Linux. The
benchmark file lives at [`tests/perf.bcyr`](tests/perf.bcyr) and is
the source of truth for what's measured.

> **Reproducibility:** `cyrius bench tests/perf.bcyr`. Bench harness
> uses `clock_gettime(CLOCK_MONOTONIC_RAW)` via `lib/bench.cyr`.
> v1.5.3+ runs noise-prone short-runtime benches multi-iter (10 outer
> rounds × 1000 inner) and medium-runtime benches 3-iter for
> min/max sampling. Mutating benches (gap-buffer fills) stay
> single-iter (multi-iter would need fresh buffers each round).

---

## v1.14.0 — 2026-12-24 (old against new; not a re-baseline)

The move from cyrius 6.7.18 to 6.7.24 and from vyakarana 2.10.0 to 2.10.2. Both
benchmark programs were built at their own pin and run in turn, eight rounds,
on one core of a machine that was busy with other work (load average about 60
on 16 cores). The times are the fastest of the eight, so read them as ratios.
The v1.12.3 table below stays the absolute baseline.

| Bench | 1.13.2 | 1.14.0 | Δ |
|---|---:|---:|---:|
| `buf_fill_1MB` | 21.8 ms | 15.9 ms | −27 % |
| `buf_fill_10MB` | 250 ms | 185 ms | −26 % |
| `buf_fill_100MB` | 2.52 s | 1.89 s | −25 % |
| `buf_move_10K_cycles_10MB` | 79.1 ms | 66.1 ms | −16 % |
| `search_forward_10MB_worst_case` | 221 ms | 169 ms | −24 % |
| `search_forward_10MB_worst_case_ic` | 349 ms | 257 ms | −26 % |
| `render_build_line_80c_x1000` | 559 µs | 449 µs | −20 % |
| `highlight_buf_1MB_cyrius` | 659 ms | 51.7 ms | −92 % |
| `highlight_buf_cache_hit_x1000` | 27.7 µs | 20.1 µs | −28 % |
| `view_frame_22rows_1MB_top_x10` | 112 ms | 95.1 ms | −15 % |
| `view_frame_22rows_1MB_end_x10` | 182 ms | 149 ms | −18 % |
| `view_lines_by_number_22rows_1MB_end_x10` | 2.07 s | 1.93 s | −7 % |

- **Highlighting.** The 1 MB fixture is the line `hello world foo` over and
  over, which flatters the new tokenizer. On real code, cyim's own
  `src/cli.cyr` (112 KB), a full highlight takes 5.4 ms, 42 ms before (the
  fastest of three alternating runs of ten).
- `search_forward_10MB_best_case` is left out: it is below the timer's floor.

---

## v1.13.1 — 2026-11-11 (new benches; not a re-baseline)

1.13.1 gives each window a view that follows the cursor. Through 1.13.0 every
frame drew from line 0. Three benches are new. Each times the buffer-side work
of one 22-row leaf's frame, the same work `_render_leaf` does, minus the writes,
×10, on the 1 MB fixture (65,536 lines).

The host was loaded (average 1.9–3.8 on 16 cores), so read these as ratios.
The v1.12.3 table below stays the absolute baseline. Ranges cover four runs.

| Bench (per frame, i.e. ÷10) | 1.13.1 |
|---|---:|
| `view_frame_22rows_1MB_top_x10`, cursor on line 0 | 5.6–6.0 ms |
| `view_frame_22rows_1MB_end_x10`, cursor on the last line | 9.4–10.3 ms |
| `view_lines_by_number_22rows_1MB_end_x10`, the same screen drawn by line number | 105–111 ms |

- **Why a frame is a few milliseconds.** The cost is the two O(n) scans every
  frame already made before 1.13.1: `buf_line_count`, and `buf_line_of` for
  the cursor. At the top, the cursor scan is free. At the end, it reads the
  whole file. The 22 drawn lines add only microseconds.
- **The line walk.** The frame finds its first line by walking back from the
  cursor (`buf_prev_line_start`), then walks forward line by line
  (`buf_next_line_start`). Drawing the same end-of-file screen by line number
  rescans from byte 0 for each row, which is 11× slower.
- **A first cut was 18.8 ms at the end** (one run, load 1.9). It counted the
  cursor's line twice and found the first line by scanning from byte 0. Both
  scans were removed before release, which halved the cost.
- **`render_build_line_80c_x1000` gained one call frame.** `render_build_line`
  now wraps `render_build_line_crlf_at`, which keeps the CRLF bounds logic in
  one copy. Alternating A/B on the same host (load 3.3–3.8), three runs each:
  1.13.0 measured 320–327 µs (min 311 µs), and 1.13.1 measured 330–362 µs
  (min 321–339 µs), so +3–9 %. The frame loop does not take this path; it
  calls `render_build_line_at` directly, at the same depth as 1.13.0's call.

---

## v1.12.3 — 2026-10-31 (current baseline, quiet host)

The first absolute numbers since 1.8.6, taken at the 1.12.x closeout on an idle
machine (load average 0.7–0.9 on 16 cores, cyrius 6.7.18). Each value is the
median of three runs' averages. The ranges are tight: the widest is
`highlight_buf_1MB_cyrius` at 256–279 ms.

| Bench | 1.8.6 | 1.12.3 | Δ |
|---|---:|---:|---:|
| `buf_fill_1MB` | 11.9 ms | 11.9 ms | — |
| `buf_fill_10MB` | 122 ms | 123 ms | +1 % |
| `buf_fill_100MB` | 1.166 s | 1.184 s | +2 % |
| `buf_move_10K_cycles_10MB` | 43.6 ms | 44.3 ms | +2 % |
| `search_forward_10MB_best_case` | 0.4 µs | 3.3 µs | not comparable: below the timer floor (~1.5 µs per read) |
| `search_forward_10MB_worst_case` | 101 ms | 103 ms | +2 % |
| `search_forward_10MB_worst_case_ic` | 161 ms | 165 ms | +2.5 % |
| `render_build_line_80c_x1000` | 251 µs | **292 µs** | **+16 %** |
| `highlight_buf_1MB_cyrius` | 279 ms | **259 ms** | **−7 %** |
| `highlight_buf_cache_hit_x1000` | 17.4 µs | 16.9 µs | −3 % |

- **Highlighting** is faster because of vyakarana 2.10.0, adopted at 1.11.1.
- **`render_build_line`** is the one real slowdown, and it arrived in a single
  step. Two alternating rounds on the same idle host, each tree at its own pin:

  | Tree | `render_build_line_80c_x1000` |
  |---|---:|
  | 1.10.1 (cyrius 6.6.2) | 258–263 µs |
  | 1.11.0 (cyrius 6.7.9) | 281–282 µs |
  | 1.12.3 (cyrius 6.7.18) | 281–287 µs |

  So the step is 1.11.0, which changed both the toolchain and the render path:
  C1 classification by UTF-8 decoding (BUG-005), and 256-colour indices
  validated through darshana's `tty_fg_256_buf` (BUG-006). The cost is about
  20 ns per rendered line, or about 1 µs for a 50-line frame. Recorded, not
  pursued.
- **Search worst case** is flat at 103–104 ms across all three trees, so the
  +5.5 % in the v1.11.2 table below was load noise.

---

## v1.11.2 — 2026-10-31 (A/B under load, not a baseline)

The 1.11.x closeout ran on a shared host, at load average ≈ 20 on 16 cores,
where every workload took about twice its 1.8.6 time. Absolute numbers from
that run would mislead. The table compares 1.10.1, built at its own pin
(cyrius 6.6.2), with 1.11.2 (cyrius 6.7.18): three alternating rounds under
the same load, each value the median of the per-run minimums.

| Bench | 1.10.1 | 1.11.2 | Δ |
|---|---:|---:|---:|
| `buf_fill_10MB` | 248.1 ms | 237.2 ms | −4 % |
| `buf_move_10K_cycles_10MB` | 92.7 ms | 90.6 ms | −2 % |
| `search_forward_10MB_worst_case` | 223.7 ms | 236.0 ms | +5.5 % |
| `search_forward_10MB_worst_case_ic` | 339.8 ms | 344.7 ms | +1.5 % |
| `render_build_line_80c_x1000` | 590 µs | 662 µs | +12 % (ranges overlap) |
| `highlight_buf_1MB_cyrius` | 644.8 ms | 580.3 ms | −10 % |

- **Highlighting:** the gain is vyakarana 2.10.0.
- **Search:** the code is unchanged since 1.10.1, so its slowdown follows the
  toolchain.
- **Render:** the change is inside the run-to-run spread.

The v1.12.3 table above replaced the 1.8.6 one as the baseline.

---

## v1.8.6 — 2026-08-23 (previous baseline)

First re-bench since v1.6.0. The 1.8.x line added bounds checks to the
per-frame render path (1.8.3) and reworked the save path twice (1.8.3
short-write handling + `fsync`; 1.8.4 atomic temp + `rename`), so the
question these numbers answer is whether any of that cost anything on the
interactive path. It did not.

| Bench | 1.6.8 | 1.8.6 | Δ |
|---|---:|---:|---:|
| `buf_fill_1MB` | 13.5 ms | 11.9 ms | −12 % |
| `buf_fill_10MB` | 140 ms | 122 ms | −13 % |
| `buf_fill_100MB` | — | 1.166 s | new |
| `buf_move_10K_cycles_10MB` | 49 ms | 43.6 ms | −11 % |
| `search_forward_10MB_best_case` | 2 µs | 0.4 µs | −79 % |
| `search_forward_10MB_worst_case` | 106 ms | 101 ms | −5 % |
| `search_forward_10MB_worst_case_ic` | 167 ms | 161 ms | −4 % |
| `render_build_line_80c_x1000` | 265 µs | 251 µs | −5 % |
| `highlight_buf_1MB_cyrius` | 307 ms | **279 ms** | **−9 %** |
| `highlight_buf_cache_hit_x1000` | 17 µs | 17.4 µs | +2 % |

**Two caveats on reading this table.**

1. **The measurement changed.** cyrius 6.5.19 made the bench framework
   measure and subtract a timer floor (1.32 µs per clock read here), so the
   1.8.6 column is not measuring quite the same thing as the 1.6.8 one.
   Treat the small deltas as "unchanged" rather than as wins.
2. **Most of the improvement is not cyim's.** The toolchain moved from
   cyrius 5.10.10 to 6.5.35 across this span. The one attributable line is
   **cold tokenize**: vyakarana 2.4.0 gives back about half of the +21 %
   the 2.0.0 streaming-API migration cost at 1.6.1 (253 → 307 → 279 ms).

**Not covered by any bench:** the save path. `buf_save_file` now does one
`stat`, one `readlink`, an `fchmod`, a full-file `fsync`, a `rename` and a
directory `fsync` where 1.8.2 did a bare `write` + `close`. That is a real
per-save cost and a deliberate trade — reporting success before the data is
durable is reporting a guess. An editor save is user-initiated and already
dominated by the `fsync`, so it is not on the interactive path; a save bench
would need fresh files per round and is not worth the harness today.

**Binary:** 1,201,632 B (CYRIUS_DCE=1), from 965,432 B at v1.6.0 — the growth
is vyakarana's 46 grammars, the LSP bundle, agnos support, and darshana.

---

## v1.6.0 — 2026-05-07 (marks)

Marks (`m<letter>` / `'<letter>`) added at v1.6.0 are not in any
benched workload — mark set/get is O(n) over a small per-buffer vec
(max 26 entries) plus an O(1) static-array lookup for global marks;
never a hot path. Binary grew +7,712 B (957,720 → 965,432) for the
new module + dispatch wiring; all other workloads stay within v1.5.3
multi-iter bands. No re-bench needed at v1.6.0.

---

## v1.5.3 — 2026-05-07 (multi-iter bench, F-CO-1 closure)

Captured against the v1.5.3 multi-iter harness. **F-CO-1 verdict:
the +18% render_build_line "regression" at v1.5.2 was 1-iter
sampling noise.** Multi-iter shows tight variance (±2% across 10
iters); the underlying perf is stable. F-CO-1 closed.

| Workload | Iters | M6 | v1.5.2 (1-iter) | v1.5.3 (multi-iter) | Verdict |
|---|---|---|---|---|---|
| `buf_fill_1MB` | 1 | 12.7 ms | 13.4 ms | 12.8 ms | within noise |
| `buf_fill_10MB` | 1 | 105 ms | 137 ms | 135.8 ms | within noise (allocator pressure variance) |
| `buf_fill_100MB` | 1 | 1.32 s | 1.28 s | 1.29 s | within noise |
| `buf_move_10K_cycles_10MB` | 3 | 51 ms | 49 ms | 47.0 ms (44.8 / 49.9) | improvement |
| `search_forward_10MB_best` | 3 | 1 μs | 1 μs | 778 ns (501 / 1067) | improvement |
| `search_forward_10MB_worst` | 3 | 108 ms | 100 ms | 102.1 ms (101.6 / 102.5) | improvement |
| `search_forward_10MB_worst_ic` | 3 | 164 ms | 164 ms | 163.3 ms (162.9 / 163.7) | within noise |
| **`render_build_line × 1000`** | **10** | **214 μs** | **252 μs** | **250 μs (249 / 253)** | **noise; F-CO-1 closed** |
| `highlight_buf` 1 MB cyrius (cold) | 1 | 265 ms | 253 ms | 258.7 ms | within noise |
| `highlight_buf` × 1000 cache hit | 10 | 17 μs | 16 μs | 15 μs (15 / 16) | improvement |

**Conclusion:** The 1.x cycle (M5 → v1.5.3) added LSP integration,
niyama regex flavors, plugin ABI extensions (3), and the
list-display popup subsystem; net binary growth +683 KB. Hot-path
edit/render perf is **stable or improved** across the board; the
2-iter min/max bands at 3-iter sampling fall within ±5% of each
other. Multi-iter at 10 rounds shows ±2% — well below the original
±10% single-iter noise estimate.

---

## v1.5.2 — 2026-05-07 (closeout cut, single-iter)

Single-iter numbers from the v1.5.2 closeout. Superseded by
v1.5.3 multi-iter above; preserved here for the F-CO-1 audit
trail. The +18% `render_build_line` here vs. M6 was the finding
that prompted multi-iter re-sampling.

| Workload | M6 | v1.5.2 | Δ |
|---|---|---|---|
| `buf_fill_1MB` | 12.7 ms | 13.4 ms | +5% (within noise) |
| `buf_fill_100MB` | 1.32 s | 1.28 s | -3% (improvement / noise) |
| `buf_move_10K_cycles_10MB` | 51 ms | 49 ms | -3.5% |
| `search_forward_10MB_worst` | 108 ms | 100 ms | -7% (improvement) |
| `render_build_line × 1000` | 214 μs | 252 μs | **+18% — F-CO-1 (now closed)** |
| `highlight_buf` 1 MB cyrius (cold) | 265 ms | 253 ms | -4.5% |
| `highlight_buf` × 1000 cache hit | 17 μs | 16 μs | -6% |

---

## M6 — 2026-04-25 (tokenbuf cache landed)

The headline result of M6.1 — closes the M5-flagged tokenize hot path:

| Workload                              | M5 baseline | M6        | Δ |
|---------------------------------------|-------------|-----------|---|
| `highlight_buf` 1 MB cyrius (cold)    | 265 ms      | 265 ms    | unchanged (first call always misses) |
| `highlight_buf` × 1000, 1 MB unchanged| (no cache)  | 17 μs total | **~15.5 M× faster** |
| `buf_fill_1MB` (cost of version bump) | 10.0 ms     | 12.7 ms   | +27% (one extra `store64` per byte) |
| `buf_fill_100MB`                      | 974 ms      | 1.32 s    | +35% |

**Read:** the cache turns the M5 "3.7 fps for per-frame retokenize"
worry into a non-issue. Read-only render frames now hit a 17 ns
pointer-compare path. The cost shows up in raw-fill: every
`buf_insert_byte` now bumps a version counter, +2.7 ns per byte. Net
win for any workflow with more renders than mutations — i.e. all
editing workflows.

Other M5-vs-M6 deltas (unchanged within noise):

| Workload                       | M5    | M6    |
|--------------------------------|-------|-------|
| `buf_move_10K_cycles_10MB`     | 50 ms | 51 ms |
| `search_forward_10MB_worst`    | 105 ms| 108 ms|
| `render_build_line` × 1000     | 225 μs| 214 μs|

---

## M5 baseline — 2026-04-25

Host: x86_64 Linux. cyim v0.1.0 + M0–M5.1 work; DCE binary 256 KB.

### Gap-buffer fill (sequential bytes)

| Workload   | Time     | Throughput | Notes |
|------------|----------|-----------:|-------|
| 1 MB fill  | 10.0 ms  | ~100 MB/s  | Geometric growth amortized; ~14 reallocs |
| 10 MB fill | 105 ms   | ~95 MB/s   | ~17 reallocs |
| 100 MB fill| 974 ms   | ~103 MB/s  | ~21 reallocs; throughput stable |

**Read:** `buf_insert_byte` is ~100 ns / byte. Dominated by per-byte
`store8` + the amortized `buf_grow` copy. Acceptable for opening
typical files; opening a 1 GB file would block for ~10 s.

**Action:** none for M5. M6 hardening can consider replacing the
naive doubling-grow with an mmap-backed growable region for large
files, but the bump-allocator design makes per-block `mremap`
non-trivial.

### Gap-buffer cursor moves

| Workload                       | Time   | Per move |
|--------------------------------|--------|---------:|
| 10 K back-and-forth, 10 MB buf | 50 ms  | ~2.5 μs  |

**Read:** the gap migration in `buf_move` is the cost. 2.5 μs / move
on a 10 MB buffer is fast enough that motion-key spam doesn't lag.

### Search scan

| Workload                              | Time     | Throughput  |
|---------------------------------------|----------|-------------|
| 10 MB, best case (match at byte 6)    | 2 μs     | — (early exit) |
| 10 MB, worst case (no match)          | 105 ms   | ~95 MB/s |
| 10 MB, worst case + ignorecase        | 170 ms   | ~59 MB/s |

**Read:** worst-case search scans every byte. Case-fold adds ~62 ns /
byte for the per-byte `_search_lower` call.

**Action:** for typical edit sessions (small files, frequent
matches), this is fine. For large-file search, Boyer-Moore would
help — queued for M6 if a real workload complains.

### Per-line render

| Workload                            | Total    | Per render |
|-------------------------------------|----------|-----------:|
| `render_build_line` × 1000, 80 cols | 225 μs   | ~225 ns    |

**Read:** the per-line render is sub-microsecond. A 24-row frame
takes ~5.4 μs of pure render work — well below the perceptual
threshold. The render path is *not* the bottleneck.

### Syntax highlighting (the hot path)

| Workload                              | Time   | Throughput |
|---------------------------------------|--------|------------|
| `highlight_buf` 1 MB, cyrius grammar  | 269 ms | ~3.7 MB/s  |

**Read:** vyakarana tokenization runs at ~3.7 MB/s for the cyrius
grammar. Per-frame retokenize on a 1 MB file would yield ~3.7 fps —
**this is the M2 "deferred until perf surfaces" point now surfacing**.

**Action:** M6 hardening should add a tokenbuf cache keyed by
(buffer-pointer, version-counter). Invalidate on every edit; reuse
between renders. Expected win: ~100× for the frame-render path on
read-only editing (which is the common case while you're navigating
or paging through code).

---

## What's *not* benchmarked yet

These are queued for M5 bite 3 (fuzz harnesses) or follow-up bites:

- **Open-from-disk** end-to-end (`cyim foo.cyr` cold start). Includes
  tty_raw, alt-screen enter, file load, first render. Hard to
  benchmark inside `cyrius bench` because it needs a real PTY —
  candidate for the Python integration smoke instead.
- **Edit-cycle latency under load** — type → render → repeat. Same
  PTY-bound issue.
- **Multi-window render** — `_render_frame_multi` walks N leaves.
  Cost scales linearly with leaf count + buffer size.
- **Undo snapshot cost** — `_snap_new_from_buf` is O(buf_len). On a
  10 MB buffer, every `i` press currently allocates 10 MB. Likely
  the next perf surface to surface; M6 candidate.

---

## Comparison receipts — M5 closeout — 2026-04-25

| Metric                       | cyim    | vim          | neovim       |
|------------------------------|---------|--------------|--------------|
| DCE binary size              | 263 KB  | ~3 MB        | ~10 MB       |
| Source LOC (editor + parser) | 4 058   | ~500 K (C)   | ~700 K (C)   |
| Source LOC (tests + grammars)| 4 927   | ~50 K        | ~80 K        |
| Source language              | Cyrius  | C            | C            |
| Embedded scripting           | none    | Vimscript    | Vimscript + Lua |
| Plugin system                | none    | yes          | yes          |
| Configuration syntax         | data (CYML) | code (Vimscript) | code (Vimscript / Lua) |

Numbers worth highlighting:

- **Binary is ~10× smaller than vim**, ~38× smaller than neovim.
- **Source is ~125× smaller than vim's editor core**, with full
  syntax highlighting (via vyakarana) and a working multi-buffer /
  multi-window / undo / search / visual / dot-repeat surface.
- The 4 058-line editor compiles to a 263 KB binary. That's
  **~64 source bytes per binary byte** — the Cyrius compiler does
  significant work, mostly through DCE.
- **No embedded scripting language.** This is the load-bearing
  refusal. Most vim / neovim CVE classes (Vimscript injection,
  Lua sandbox escapes, plugin escapes) are absent by design.

These numbers are receipts, not goals. cyim's win condition is
**zero attack surface + sovereign codebase + auditable end-to-end**,
not raw perf. The perf bar is "doesn't make you wait."

### Test surface receipts

| Suite               | Count    |
|---------------------|----------|
| .tcyr suites        | 18       |
| .tcyr assertions    | 812      |
| PTY-driven E2E checks | 14     |
| Fuzz harnesses      | 3        |
| Performance benches | 8        |
| Bundled grammars    | 11       |

### Build receipts

| Build               | Size     | Note |
|---------------------|----------|------|
| `cyrius build` (default) | 263 KB | DCE on by default |
| `CYRIUS_DCE=1 cyrius build` | 263 KB | Explicit DCE; same |
| M0 stub             | 58 KB    | Hello-world baseline |
| M1 closer (no highlighting) | 102 KB | +44 KB for the editor |
| M2 closer (with vyakarana) | 162 KB | +60 KB for tokenize + grammars |
| M3 closer (multi-window) | 226 KB | +64 KB for registry + windows |
| M4 closer (search + undo + visual) | 256 KB | +30 KB for the muscle-memory layer |
| M5 closer (this) | 263 KB | +7 KB for `:set` + bench dep wiring |

Each milestone added ~30–60 KB. The largest single addition was M3's
multi-window layer (+64 KB for the registry + window tree + per-leaf
status row). The smallest was M5's polish layer (+7 KB).

---

*Format: timestamps from `cyrius bench`'s `bench_report` output;
human-readable summaries above each table. Add new runs by
appending sections — never overwrite, so the history is recoverable
from this file alone.*
