# cyim — State Snapshot

> **Volatile.** This file is the **live state** of the project — current version, sizes, test counts, in-flight slot, consumer build status. Refreshed every release. Don't put durable rules here (those live in [`CLAUDE.md`](../../CLAUDE.md)); don't put release history here (that lives in [`CHANGELOG.md`](../../CHANGELOG.md)); don't put sequencing here (that lives in [`roadmap.md`](roadmap.md)).

*Last bumped: 2026-12-24 (v1.14.0 — **cyrius 6.7.24 and what it cleared**: extended attributes and ACLs across a save, GNU BRE with backreferences, a language server with a clean signal state; BUG-010 fixed; regex searches that give up are errors). Before it, 2026-12-10 (v1.13.2 — cyim-lsp 1.5.5, no source change).*

---

## Version

- **VERSION**: `1.14.0`
- **Cyrius toolchain pin**: `6.7.24`
- **Last release**: `1.14.0` — **Minor.** 2026-12-24. Full entry in CHANGELOG; audit at [`docs/audit/2026-12-24-1.14.0-audit.md`](../audit/2026-12-24-1.14.0-audit.md). Before it: `1.13.2`, 2026-12-10.

## Binary

- **`build/cyim`** (CYRIUS_DCE=1): **712,168 B** (1.13.2: 1,092,568 B)
  - No code was removed for it: the drop comes with cyrius 6.7.24 and the new bundles. Without `CYRIUS_DCE` the binary went from 1,313,752 B to 1,148,848 B.
  - **`build/cyim_agnos`**: 678,536 B — static x86-64 ELF64 (1.13.2: 1,072,704 B). The `--agnos` build is a CI gate since 1.11.2. Last run full-screen on the real agnos kernel under QEMU at 1.13.1 (`scripts/agnos-fullscreen-test.py` PASS), **not at 1.14.0**.
  - **`build/cyim_aarch64`**: 1,113,584 B — ARM aarch64 ELF64 (1.13.2: 1,551,360 B). The whole suite runs under qemu-aarch64 (`cyrius test --aarch64`, 1620 / 0), a CI gate since 1.11.2.
  - Per-release size history is in CHANGELOG's per-version Binary sections.

## Tests

- **`cyrius test`**: **25 suites, 1620 assertions** PASS, 0 failures, **0 warnings** *(+99 at 1.14.0: 85 in `tests/roundtrip.tcyr`, for extended attributes, ACLs and read-only files across a save, and 14 in `tests/tty.tcyr`, for whose terminal it is when a signal comes. The run also counts `src/test.cyr`, the `[build] test` entry, as a 26th unit; it asserts nothing)*
- **`cyrius test --aarch64`** (qemu-aarch64): the same 25 suites / 1620 / 0. A CI step (`cross-targets`) since 1.11.2.
- **`cyrius fuzz`**: **6 harnesses**, all PASS — `fuzz/{buffer,driver,tokenizer,feed,diff}.fcyr` + `tests/cyim.fcyr`. New at 1.12.2: `fuzz/diff.fcyr`, the diff's **round-trip** property (400 pairs, 40 of them past the Myers cap; a strict applier must turn every diff back into its new text). At 1.11.0: `fuzz/feed.fcyr`, the key decoder's split-independence.
- **CLI smoke** (`tests/cli_smoke.sh`): **313 PASS** (+41 at 1.14.0: GNU BRE, backreferences, searches that give up).
- **Integration smoke** (`tests/integration_smoke.py`): all PASS, **94 PASS lines** (93 and a SKIP where the host gives a user no namespaces). New at 1.14.0: the terminal after SIGTERM, SIGHUP and SIGINT, an ignored SIGHUP, `--probe`, and the same signals where cyim is not waiting for a key (blocked in a write to a stand-in `cyrius-lsp` or to a terminal that nobody reads, in the background, short of descriptors, as process 1 of a container), and a second signal while cyim is still giving the terminal back; a stand-in `cyrius-lsp` that records its blocked signals and how often it is started; and a save over a running program. Of the 19 new cases 16 fail against 1.13.2. One of these, a signal in the background without `/proc`, looks only at how the new handler falls back. Since 1.13.1: 11 view checks on a real 24 × 80 PTY (lines on screen and the cursor row after `G`, PgDn, `40 j`, arrows, `Ctrl-d` / `Ctrl-u` / `Ctrl-f`; 8 fail against 1.13.0), and the BUG-007 / BUG-008 key cases, including a `--headless` read of exactly `ESC O P`. Since 1.12.3 it includes `line_verbs_model`, 300 random `--replace-lines` / `--batch-lines` cases against an independent Python model (invalid ones must be refused with the file byte-identical). ⚠ Its PTY cases since 1.11.0 reset SIGPIPE to SIG_DFL in the child — Python starts with SIGPIPE ignored and an exec'd child inherits that, which hides exactly the SIGPIPE deaths those cases look for. DCE parity build re-runs it green.
- **LSP smoke** (`tests/smcyr/lsp_fold.smcyr`): **13 passed, 0 failed**. A CI gate since 1.9.1.
- **agnos full-screen** (`scripts/agnos-fullscreen-test.py`, out-of-band, needs agnos / gnoboot / agnoshi builds): PASS at 1.13.1 — `ZED` typed through kbscan#42 and saved.
- **`cyrius audit`**: fmt / lint / tests / bench stages clean; exits 1 on its docs stage — **48 undocumented public fns, all in `tests/` and `fuzz/`** (test helpers and `main`s), re-run at 1.14.0. Since cyrius 6.7.12 its fmt stage takes `cyrfmt --check`'s verdict, so the two no longer disagree.
- **Performance benches** (`tests/perf.bcyr`): **re-baselined at 1.12.3 on a quiet host** (load 0.7–0.9) — the current table in [`BENCHMARKS.md`](../../BENCHMARKS.md). Against 1.8.6: highlighting −7 %, `render_build_line` +16 % (all of it at 1.11.0, ~20 ns per line), everything else within 2.5 %. At 1.14.0, on a loaded host, old against new: 7 to 28 % less time, highlighting real code about 8 times as fast. New at 1.13.1, under load (not a re-baseline): a 22-row view frame on the 1 MB fixture is 5.6–6.0 ms at the top and 9.4–10.3 ms at the end; `render_build_line` by number is one call deeper, +3–9 % in an A/B.
- **Documentation**: `cyrius doc --check` reports **0 undocumented public fns** across `src/` + `src/plugins/`.
- **Cleanliness**: `cyrius lint` 0 warnings and **0 untracked deferrals** across `src/`, `src/plugins/`, `tests/` and `fuzz/` (re-run at 1.14.0). `cyrfmt --check` clean. Dead-code floor **29**, the same as 1.13.1, every symbol with a caller.
- **Security**: most recent pass is the [1.14.0 release audit](../audit/2026-12-24-1.14.0-audit.md) — one MEDIUM (BUG-010) and one LOW fixed, and the two residuals carried since 1.8.4 (R-1a) and 1.11.0 (the language server's signals) closed. 0day-corpus survey in [`docs/security/2026-04-25-0day-corpus.md`](../security/2026-04-25-0day-corpus.md); trust-model ADR at [`docs/adr/0001-trust-model.md`](../adr/0001-trust-model.md).

## CI / Release

- **Toolchain install**: both `.github/workflows/{ci,release}.yml` delegate to the upstream `scripts/install.sh`, fetched from the **tag** named by `[package].cyrius` (immutable ref; the script carries the release signing pubkey for that version), and assert `~/.cyrius/versions/<pin>/lib` exists right after.
  - ⚠ Do **not** reintroduce a hand-rolled `curl -sLO` of the release tarball. Beyond the layout, install.sh is what verifies the `.sha256` and the signature. Since 1.14.0 it is downloaded to a file and then run, never piped into `sh`.
- **CI gates** (`build-and-test` job): install → verify layout → deps → fmt → build → ELF → lint (`src/` + `src/plugins/`) → test → fuzz → bench → CLI smoke → LSP smoke → PTY integration smoke → DCE parity. Plus independent `cross-targets` (new at 1.11.2: `--agnos` and `--aarch64` DCE builds, then `cyrius test --aarch64` under qemu-user — about 15 s locally), `security` and `docs` jobs. New suites and harnesses are auto-discovered (`tests/*.tcyr`, `fuzz/*.fcyr`).
  - The fmt gate is a per-file loop, so that every unformatted file is named at once.
- **Not gated**: `cyrius audit` (its docs step counts test helpers) and the agnos full-screen run (it needs agnos, gnoboot and agnoshi builds).

## Cycle in flight

**Current cycle: 1.14.x — open.** 1.14.0 opened it with the move to cyrius 6.7.24. Next in the line, per [`roadmap.md`](roadmap.md): bracketed paste (a design decision first), then 1.15.x, the commands that do less than they say.

**Open bugs: one.** BUG-009 (filed at 1.13.1, planned for 1.15.x with `:set tabstop`): text past the window's width cannot be seen — no sideways scroll or wrap, and `$` on a long line takes the cursor off the right edge.

**Issues:** `docs/development/issues/` holds only `archive/` since 1.13.1 (both remaining issues were closed long before and re-verified).

⚠ ADR 0005's **live obligation** stands: every new `.cyimrc` key must be classified local-overridable or home-only when it is added. Every open or deferred item is in [`roadmap.md`](roadmap.md), organized by version line.

**Save semantics** are [ADR 0006](../adr/0006-atomic-save.md): atomic by default, in-place for seven enumerated file shapes (the seventh, attributes a new file would not have, since 1.14.0). `buf_save_was_atomic()` reports which path the last save took.

## Consumers

| Consumer | Status | Notes |
|---|---|---|
| `agnoshi` | Planned | Wires when the AI shell embeds cyim |
| `aethersafha` | Planned | Wires when the desktop compositor hosts cyim |
| `daimon`-orchestrated agents | Surface ready (since v1.2.0) | Drive cyim via `--headless` (full keymap) or one-shot CLI verbs (`--write`, `--replace[-all]`, `--replace-files[-all]`, `--replace-lines`, `--grep[files]`, `--batch`, `--batch-lines`) with composable modifiers (`--expect[/-not/-N/-1/-first]`, `--all`, `--context=`, `--regex=`, `--wc[=l]`, `--fuzzy-edits=`, `--dry-run`). `daimon` integrates when ready. |

## Dependencies

- **stdlib (auto-prepended)**: `syscalls`, `alloc`, `fmt`, `io`, `fs`, `str`, `string`, `vec`, `args`, `hashmap`, `assert`, `bench`, `regex`, `niyama`.
- **niyama** (the `--regex` engines besides `ere`; provides `niyama_{bre,re2,pcre,fuzzy,vim}_*`) is vendored and locked since 1.14.0. From 1.11.0 to 1.13.2 the compiler took the toolchain's own copy. `src/main.cyr` still includes it by name.
- **External Cyrius deps**:
  - `vyakarana` **2.10.2** — token-level grammar/tokenizer; **49** bundled grammars, all routed by `src/lang.cyr` (extension + basename probes) except `asm_aarch64`. `grammars/*.cyml` is a copy of the tag's `grammars/`, re-synced at every bump: the editor loads grammars from disk by absolute path, never from the bundle's embedded copies, so a stale file ships silently (`tests/lang.tcyr` loads each through that path, but cannot tell a stale file from a current one). ⚠ Routing a language is only half of it: `src/highlight.cyr`'s `hl_grammar_name` table must also name the grammar, because `highlight_init()` suppresses vyakarana's own `bootstrap_grammars()`; `tests/lang.tcyr` asserts both directions. The file names new in 2.10.2 (`.pyi`, `.mts`, `Rakefile`, …) are not in `src/lang.cyr`. `.asm` stays on `asm_x86_64` although vyakarana's `nasm` also claims it.
  - `cyim-lsp` **1.5.6** — LSP client plugin; consumed via `lib/cyim-lsp.cyr` distfile, glue in `src/plugins/lsp_glue.cyr`. Self-contained bundle; needs cyrius 6.7.22 or later. Under `--agnos` the spawn half is compiled out and cyim registers no LSP hooks. 1.5.6 answers both of cyim's asks: the server starts with an empty signal mask, and a server that will not start is not started again until `:lsp-restart`. `:lsp-find-refs` / `:lsp-goto-def` block for up to 5 s, a start for up to 10 s.
  - `darshana` **1.8.1** — TTY / raw-mode primitives extracted from cyim's `src/tty.cyr` donor source; cyim is primary donor and first consumer. API frozen since 1.0.0 (darshana ADR 0003), additive since; its AGNOS arm needs cyrius ≥ 6.7.22. cyim uses: termios (`tty_raw`, `tty_cooked`), screen (`tty_alt_enter` / `_leave`, `tty_clear`, `tty_cursor_home`, `tty_move`), `tty_winsize`, the signalfd pair plus `tty_read_signal` (resize watch), `TTY_SIGMASK_PIPE` (SIGPIPE guard) and `TTY_SIGMASK_EXIT` (the signals that end cyim, 1.14.0), `tty_sanitize_buf` (untrusted text outside the buffer), and the SGR composers `tty_fg_256_buf` / `tty_sgr_buf` / `tty_sgr_reset_buf` / `tty_sgr` / `tty_sgr_reset`, plus `tty_dec_buf`. Teardown follows darshana ADR 0002 as amended at 1.1.4 (cooked first, signalfds last). What cyim deliberately does not adopt, and why, is in [`roadmap.md` § Dependency notes](roadmap.md).

## Verification Hosts

- **x86_64 Linux** — primary dev host; verified continuously.
- **aarch64 Linux** — the full suite runs under qemu-aarch64 in CI since 1.11.2 (`cyrius test --aarch64`, 1620 / 0 at 1.14.0). Not run on real hardware (Pi) this cut.
- **Apple Silicon Mach-O** — out-of-band; not blocking.
- **Windows PE32+** — out of scope (TTY editor; Linux/macOS/BSD targets only).

## Bootstrap Chain

`cyrius 6.7.24` → `lib/`, **generated** by `rm -rf lib/ cyrius.lock && cyrius deps` from `[deps].stdlib` plus the three `[deps.*]` bundles and their sidecars (50 files; `cyrius deps --locked` verifies it against `cyrius.lock`). The lock file goes too, because `cyrius deps` keeps the commits it finds there when a tag moves → `src/main.cyr` → `build/cyim`.
