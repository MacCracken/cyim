# Security policy — cyim

## Reporting a vulnerability

Email **yeoman.maccracken@gmail.com** with subject prefix
`[cyim security]`. Or open a private security advisory through
GitHub's Security tab.

Please don't open public issues for vulnerabilities until a fix
ships and a CVE (if applicable) is assigned.

A response acknowledging receipt typically lands within a few
days. cyim is a single-maintainer project; we'll work with you
on disclosure timing.

## Threat model

cyim is documented in [ADR 0001](docs/adr/0001-trust-model.md)
as **an interactive editor for a single local user. It is not a
privilege boundary.** That ADR is the load-bearing reference
for what counts as a vulnerability vs. an accepted trade-off.

In particular:

- The user is trusted. Every byte cyim reads from stdin, every
  path the user types, every `.cyimrc` it loads is trusted to
  the degree the invoking shell trusts the user.
- File content from disk is treated as untrusted *for display*
  but trusted to be data — C0 control bytes are `^X`-substituted
  in render (closes M5 audit F-1), C1 controls are shown as `<xx>`
  (1.11.0, BUG-005), and text cyim prints that is not the buffer —
  file names, messages, plugin segments, picker rows — has its
  controls shown as `?` (1.11.0). The buffer's bytes are *not*
  parsed for commands, modelines, scripts, or anything else.
- The binary is not setuid / setgid / setcap-wrapped. Running
  cyim under sudo gives cyim root's privileges; that's the
  user's choice.

If you find a vulnerability that breaks the threat model — for
example, an attacker-controlled file that escapes the
buffer-as-data invariant — that's a real finding and we want
to hear about it.

If you find a behavior that's accepted under the trust model
(e.g., `:e <path>` accepts `../`; `:w` follows symlinks;
opening a 200 MB file uses 200 MB of memory) and would change
the trust model to fix, please open a discussion or PR rather
than a security report — those decisions belong in
[`docs/adr/`](docs/adr/), not in CVE filings.

## What's in scope

- Buffer / parser / dispatch correctness (memory safety,
  integer overflow, out-of-bounds reads/writes)
- Terminal escape injection from buffer content
- `.cyimrc` parser correctness (data, not code, but malformed
  input shouldn't crash)
- Vyakarana grammar parser correctness when fed adversarial
  `.cyml` files (see also: vyakarana's own SECURITY.md)
- LSP protocol surface — adversarial `cyrius-lsp` server output
  (publishDiagnostics frames, JSON-RPC bodies). cyim-lsp
  v1.0.1's F-1/F-2/F-3 audit findings are closed; subsequent
  parser regressions in the bundled distfile are in-scope here
  too. See cyim-lsp's
  [`docs/audit/`](https://github.com/MacCracken/cyim-lsp/tree/main/docs/audit).
- Plugin ABI surfaces — buffer / pointer / argument validation
  in `plugin_register_*` / `plugin_buf_load_file` /
  `plugin_list_display`. Plugins are trusted code per the
  [ADR 0001 trust model](docs/adr/0001-trust-model.md), but the
  ABI itself shouldn't crash on malformed inputs from a
  well-behaved plugin.
- Any deviation from the [ADR 0001](docs/adr/0001-trust-model.md)
  trust model

## What's out of scope (for security reports — file as feature
requests instead)

- Refusal §0 features cyim explicitly doesn't ship
  ([CONTRIBUTING.md](CONTRIBUTING.md) lists them)
- Threat-model expansions (setuid mode, sandbox, restricted
  mode) — file an ADR proposal, not a CVE
- Performance issues without a security angle — file a perf
  issue and reference [`BENCHMARKS.md`](BENCHMARKS.md)

## Past audits

- [2026-04-25 — Initial security audit (M5)](docs/audit/2026-04-25-security-audit.md)
- [2026-04-25 — M7 pre-v1.0 audit](docs/audit/2026-04-25-m7-audit.md)
- [2026-04-25 — 0day / CVE corpus survey](docs/security/2026-04-25-0day-corpus.md)
- [2026-05-07 — 1.5.x closeout audit](docs/audit/2026-05-07-1.5x-closeout.md)
  (post-LSP-fold-in; security re-scan included)
- [2026-05-09 — 1.6.x closeout audit](docs/audit/2026-05-09-1.6x-closeout.md)
- [2026-08-23 — 1.8.x P(-1) hardening audit](docs/audit/2026-08-23-1.8x-hardening.md)
- [2026-08-23 — 1.9.x closeout audit](docs/audit/2026-08-23-1.9x-closeout.md)
- [2026-10-12 — 1.11.0 release audit](docs/audit/2026-10-12-1.11.0-audit.md)
- [2026-10-31 — 1.11.1 release audit](docs/audit/2026-10-31-1.11.1-audit.md)
- [2026-10-31 — 1.11.x closeout audit](docs/audit/2026-10-31-1.11x-closeout.md)
- [2026-10-31 — 1.12.0 release audit](docs/audit/2026-10-31-1.12.0-audit.md)
- [2026-10-31 — 1.12.1 release audit](docs/audit/2026-10-31-1.12.1-audit.md)
- [2026-10-31 — 1.12.2 release audit](docs/audit/2026-10-31-1.12.2-audit.md)
- [2026-10-31 — 1.12.x closeout audit](docs/audit/2026-10-31-1.12x-closeout.md)
- [2026-10-31 — 1.13.0 release audit](docs/audit/2026-10-31-1.13.0-audit.md)
  (**most recent**)

State at v1.0: 0 CRITICAL / 0 HIGH / 0 MEDIUM; 8 LOW findings
all triaged with rationale.

State at v1.5.2: 0 CRITICAL / 0 HIGH / 0 MEDIUM; 4 LOW from the
1.5.x closeout (perf re-bench, refactor wait-for-third,
prefix-clear hardening, URL-decode for `file://` URIs). All
patch-sized, tracked in
[`docs/development/roadmap.md`](docs/development/roadmap.md).

State at v1.6.0: 0 CRITICAL / 0 HIGH / 0 MEDIUM. F-CO-1 / F-CO-3 /
F-CO-4 closed at v1.5.3 (multi-iter bench confirmed perf was 1-iter
sampling noise; defensive prefix-clear in `plugin_list_display`;
URL-decode for `file://` URIs via cyim-lsp 1.2.1's `lsp_uri_decode`).
F-CO-2 stays informational. v1.6.0's marks feature added no new
attack surface — module-internal storage; no untrusted-input parser
paths; no syscall surfaces; key dispatch reuses the existing
prefix-keymap mechanism. Trust model unchanged.

State at v1.8.6: **1 HIGH / 1 MEDIUM / 3 LOW, all fixed** — the first
non-LOW findings in cyim's history, from the
[1.8.x P(-1) hardening audit](docs/audit/2026-08-23-1.8x-hardening.md).

- **HIGH — silent data loss on every write path.** `buf_save_file`
  treated a short `write(2)` as a completed one, so `:w` cleared the
  modified flag and all six agent CLI verbs exited 0 on a truncated
  file. Measured: 475 of 575 bytes destroyed, exit code 0. Reported
  from v1.8.3; the failure was made *harmless* at v1.8.4, where saving
  became atomic (sibling temp + `rename`) per
  [ADR 0006](docs/adr/0006-atomic-save.md) — a failed write now leaves
  the original bit-for-bit intact.
- **MEDIUM — out-of-bounds write from a `.cyimrc` value.** An
  unvalidated palette code reached a backward-filled buffer index and
  overran the render buffer's escape reservation. Fixed at both the
  config boundary and the sink.
- **LOW ×3** — render scratch buffers bounded by terminal geometry
  rather than their own size (latent until resize support lands); an
  i64-undersized itoa scratch; an integer parser that wrapped instead
  of rejecting.

Open from that audit at the time: **R-1a** (extended attributes and ACLs are
not carried across the atomic save path; closed at v1.14.0) and
[**ADR 0005**](docs/adr/0005-cyimrc-cwd-trust-boundary.md) — the policy
question of whether `.cyimrc` should be loaded from the *current
directory* at all. `.cyimrc` is cwd-relative, so it is the directory's
input rather than the invoking user's, which
[ADR 0001](docs/adr/0001-trust-model.md)'s "the user is trusted" clause
does not reach. The memory-safety half is fixed regardless; the policy
half is Proposed with four costed options. Today's blast radius is a
wrong colour — the reason to settle it is that the config surface is
scheduled to widen to keymaps.

F-CO-2 stays informational.

State at v1.11.0: the four bugs darshana's consumer survey filed are
closed (BUG-003 … BUG-006), and the cut found and fixed three more —
from the [1.11.0 release audit](docs/audit/2026-10-12-1.11.0-audit.md):

- **MEDIUM — the editor died with its language server.** A write to a
  dead server's stdin raised SIGPIPE and killed cyim with unsaved edits,
  the terminal left raw. Fixed with a drained SIGPIPE guard (darshana
  `TTY_SIGMASK_PIPE`).
- **LOW–MEDIUM — escape injection outside the buffer.** File names,
  status messages, plugin segments, the command line and LSP picker rows
  (which quote other files) were written raw; a crafted file name
  retitled the terminal. Fixed with darshana's `tty_sanitize_buf`.
- **LOW — `:e` broken on aarch64** by a raw x86_64 syscall number.

Residual: the LSP server inherits cyim's blocked SIGWINCH / SIGPIPE
through the cyim-lsp bundle's own fork + exec (closed at v1.14.0), and
R-1a. ADR 0005 was decided at v1.9.2.

State at v1.11.1: one LOW from the
[1.11.1 release audit](docs/audit/2026-10-31-1.11.1-audit.md), found by
cyrius 6.7.18's lint and fixed — 24 CLI messages wrote one byte past their
string literal (its NUL) to stderr. The toolchain and dependency deltas add
nothing reachable from cyim; the residuals above carry.

State at v1.11.2: the [1.11.x closeout](docs/audit/2026-10-31-1.11x-closeout.md)
reviewed everything since 1.9.3 and found six LOW defects, none memory-unsafe.
Five are fixed with tests. Among them are a status row that could overrun the
terminal width, and a main loop that could spin on a persistent `epoll_wait`
error. The sixth, rxvt's `$`-final keys swallowing the next key, is BUG-008.
The residuals above carry.

State at v1.12.0: the [1.12.0 release audit](docs/audit/2026-10-31-1.12.0-audit.md)
found nothing. The agent CLI's failure messages now quote part of a `--batch`
pair's OLD. That excerpt is the only new path from input to output. It is
capped at 60 bytes and sanitized, so an escape sequence in the caller's text
cannot reach a terminal through stderr.

State at v1.12.1: the [1.12.1 release audit](docs/audit/2026-10-31-1.12.1-audit.md)
found nothing. The replace verbs gained `--expect` / `--expect-not`, which parse
a pattern the CLI already parsed for `--write` and `--batch`. The pattern is used
only as a bounded literal needle and is never echoed.

State at v1.12.2: the [1.12.2 release audit](docs/audit/2026-10-31-1.12.2-audit.md)
found nothing. `--dry-run` adds a unified diff (`src/diff.cyr`), which reads only
the two buffers the edit already held and writes only stdout. Every index in it
is bounded by its own line counts, and a cap bounds both its time and its
memory. The diff carries the file's bytes unsanitized, as `--grep` does, because
a sanitized diff would not apply. A dry run never opens its target for writing.

State at v1.12.3: the [1.12.x closeout](docs/audit/2026-10-31-1.12x-closeout.md)
reviewed the whole line and found four defects, none memory-unsafe. Three are
fixed with tests:
- **A file read error loaded as success.** It came back as empty or truncated
  content, so `--replace-lines` given a directory as its new-content file
  deleted lines and exited 0. A mid-file I/O error could have let a replace
  verb save over a half-read file.
- **`--write --dry-run` misjudged unreadable and non-regular targets.**
- **Dry-run diffs for paths with a space did not apply.**

The fourth is recorded for a contract decision: a failed write to stdout is not
reported by `--grep`, `--wc` or `--dry-run`. The new line verbs read only input
the CLI already accepted, and echo it only through the sanitized 60-byte
excerpt.

State at v1.13.0: the [1.13.0 release audit](docs/audit/2026-10-31-1.13.0-audit.md)
found nothing. The cut closes the 1.12.x review's fourth finding: a failed write
to stdout is now exit 7 instead of a false success.

State at v1.13.1: the [1.13.1 release audit](docs/audit/2026-11-11-1.13.1-audit.md)
found nothing. The cut adds a scrolling view and decodes three more key shapes:
PgUp / PgDn, rxvt's `$` keys (BUG-008) and SS3 (BUG-007). Neither decoder rule
can take a terminal reply for a key, and `--headless` never decodes SS3. One
latent bound of the 1.8.5 shape, a line buffer sized by a bare literal, now
uses its constant. The residuals above carry.

State at v1.14.0: the [1.14.0 release audit](docs/audit/2026-12-24-1.14.0-audit.md)
closes both residuals that the audits above carried, and fixes two more
defects, none memory-unsafe:

- **R-1a — a save dropped a file's extended attributes and ACLs.** Such a file
  is now written in place ([ADR 0006](docs/adr/0006-atomic-save.md),
  condition 7).
- **The language server ran with cyim's signals blocked.** cyim-lsp 1.5.6
  starts it with an empty mask.
- **MEDIUM — a signal from outside left the terminal raw (BUG-010).** SIGHUP,
  SIGINT and SIGTERM now give the terminal back first. Unsaved changes are
  still lost.
- **LOW — a regex search that ran out of steps counted as "no match".**
  `--replace-all` could change part of a file and exit 0. It is now an error
  (exit 2), and nothing is written.
