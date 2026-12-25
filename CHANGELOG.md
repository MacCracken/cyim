# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [1.14.0] — 2026-12-24

**cyrius 6.7.24, and what it cleared.** A save keeps a file's extended
attributes and ACLs, `--regex=bre` has GNU's operators and backreferences, and
the language server starts with a clean signal state. This cut also fixes
BUG-010, a terminal left raw when a signal ends cyim, and regex searches that
gave up and said "not found". "Before" below is the released 1.13.2.

Audit: [`docs/audit/2026-12-24-1.14.0-audit.md`](docs/audit/2026-12-24-1.14.0-audit.md).

### What a script may notice

| Call | 1.13.2 | 1.14.0 |
|---|---|---|
| `--regex=bre` with `\+` `\?` `\|` `\w` `\b` | The plain character: `a\+b` found `a+b` | GNU's operators: `a\+b` finds `ab` and `aab`. For a plain `+` write `+` |
| `--regex=bre` with `\(ab\)\1` | "invalid regex pattern", exit 2 | Finds `abab` |
| `--regex=bre` with several matches from one start | The first one found: `xa*\(ab\)*` took `xaaa` of `xaaab` | The longest: `xaaab` |
| `--regex=pcre`, and the search needs too many steps | "OLD not found" (4), no match (1), or a partial `--replace-all` with exit 0 | Exit 2, a message, nothing written |
| Saving a file that has an ACL or another extended attribute | A new file without it | The same file, written in place |
| The same, and the file is a program that is running | A new file without it | "save failed", exit 1, nothing changed |
| SIGTERM, SIGHUP or SIGINT to the editor | Ends at once, terminal raw | Terminal restored, then ends by that signal |

### Fixed — BUG-010: a signal from outside left the terminal raw

Found by darshana 1.8.1's audit. A closing terminal, or `kill`, ended cyim
before its teardown: raw mode on, alternate screen not left.

- **The fix.** SIGHUP, SIGINT and SIGTERM have a handler. It puts the terminal
  back and then lets the same signal end cyim, so cyim's parent sees the same
  status as before.
- **It does not wait for the main loop.** cyim ends as promptly as before while
  a language server does not answer or does not read. On a terminal that nobody
  reads, it stops trying to leave the alternate screen after half a second.
- **A second signal does not cut it short.** GNU `timeout 60 cyim file` sends
  one to cyim and then one to the whole process group.
- **In the background it leaves the terminal alone.** After `cyim file &` or a
  stop, the terminal belongs to the shell. `kill %1` ends cyim there too.
- **`--probe`**, which is raw for 50 ms, is protected in the same way.
- **A signal that cyim's parent ignores stays ignored** (`nohup cyim …`).
- **As process 1 of a container** cyim exits with 143, 129 or 130. 1.13.2 ran
  on: the kernel drops such a signal when process 1 has no handler for it.
- **Unsaved changes are still lost.** Writing them somewhere is a design
  decision of its own (roadmap § Demand-gated).
- agnos is unchanged. It has no signal handlers.

### Fixed — a save dropped extended attributes and ACLs (R-1a)

Since 1.8.4 a save writes a new file and renames it over the old one, and the
new one did not have what `setfattr`, `setfacl` or an SELinux relabel had put
on the old. The [ADR 0006](docs/adr/0006-atomic-save.md) list of files that are
written in place has a seventh entry: the attributes of the two files differ.

- **Compared, not copied.** With SELinux every file has a label, and a new file
  in the same directory normally gets the same one. Such a save stays atomic.
- **The other direction too.** A directory's default ACL gives every new file
  an ACL. A save there no longer puts one on a file that had none.
- **A read-only file of your own is still saved**, with or without attributes.
  A rename does not ask for the file's write permission, and a write in place
  does. So cyim gives itself that permission for the moment it opens the file,
  and takes it back before it writes.
- **What it costs.** A write that fails half way through such a file leaves it
  half written, as with symlinks and hardlinks. And a program that has
  attributes cannot be saved while it runs, because the kernel lets nobody
  write into it.
- **File capabilities are not kept.** The kernel removes them from any file
  that is written to. 1.13.2 lost them too.

### Fixed — a regex search that gave up said "not found"

`pcre` searches by backtracking and stops after a number of steps, and so does
`bre` with a backreference, which is new in this release. cyim took a search
that had stopped for one that found nothing.

- **`--replace-all` could change part of a file** and exit 0. `--replace`
  answered "OLD not found" for text that was there. `--grep` left the line out.
  All three now say that the search gave up, and exit 2. A replace verb writes
  nothing then.
- **The limit grows with the text.** It was 1,000,000 steps for a search, which
  ordinary patterns used up after about 300 KB of a file. It is now 128 steps
  more for each byte of the text. So a hard pattern on a text of several
  megabytes can run for tens of seconds before it gives up.

### Changed — the regex engines

They come with the toolchain: niyama 1.1.0 → 1.2.3, and the stdlib's own regex
for `ere`.

- **`bre` is POSIX's grammar with GNU's operators.** Besides the rows above,
  `^*` finds a line that starts with `*`, where it matched every line.
  `tests/cli_smoke.sh` holds cyim against GNU grep and GNU sed for these.
- **`ere`, `bre`, `re2` and `vim` search a line once.** They started over at
  each byte. `a.*b` over a line of 8,000 `a` took 16 to 18 seconds in each of
  them, and takes 5 to 14 ms.
- **Text that is not UTF-8** is read strictly by `re2`, `pcre`, `vim` and
  `fuzzy`: an overlong form is no letter any more.

### Fixed — the language server

All three come with cyim-lsp 1.5.6; cyim had asked for the first two.

- **It starts with no signals blocked.** It had inherited cyim's blocked
  SIGWINCH and SIGPIPE.
- **A server that will not start is started once, not at every edit.**
  `:lsp-restart` tries again. A PTY test with a server that ends at once counted
  11 starts with 1.13.2, and one now.
- **`:lsp-find-refs` and `:lsp-goto-def` wait up to 5 seconds** for the answer.
  They gave up after some milliseconds, and ended in "no response from server"
  while the server was still compiling the file.

### Changed

- **Toolchain `6.7.18` → `6.7.24`**, **vyakarana `2.10.0` → `2.10.2`**,
  **cyim-lsp `1.5.5` → `1.5.6`**, **darshana `1.7.0` → `1.8.1`**.
- **Highlighting.** vyakarana 2.10.2 changes tokens in 45 of its 49 grammars. An
  apostrophe in HTML, XML, YAML or INI text no longer colours what follows as a
  string, and keyword lists were checked against each language. `grammars/` is
  re-synced from the tag. The file names that it newly knows (`.pyi`, `.mts`,
  `Rakefile`, …) are not in cyim's own table yet.
- **`lib/niyama.cyr` is vendored**, with six leaves that it and the bundles
  need, so `cyrius.lock` covers the regex engines: 43 rows → 50. From 1.11.0 on
  the compiler had taken them from the toolchain's own folder.
- **The resize watch uses the stdlib's `epoll_event_set` / `epoll_event_data`**
  instead of its own copy of the two event layouts.
- **`cyrius build` without arguments writes `build/cyim`.** It wrote `cyim` into
  the root of the repository, and such a binary had been committed there. It is
  gone.
- **The workflows download the toolchain's installer to a file and then run
  it.** In `curl | sh` a failed download left the shell an empty script, which
  succeeds.
- **Test programs end in `SYS_EXIT`,** not in a literal 60, which is another
  call on agnos.

### Sizes and speed

| DCE build | 1.13.2 | 1.14.0 |
|---|---:|---:|
| x86_64 | 1,092,568 B | 712,168 B |
| agnos | 1,072,704 B | 678,536 B |
| aarch64 | 1,551,360 B | 1,113,584 B |

Highlighting cyim's own `src/cli.cyr` (112 KB) takes 5.4 ms, 42 ms before. The
other benches take 7 to 28 % less time. Both compare the fastest of several
alternating runs on a loaded machine ([`BENCHMARKS.md`](BENCHMARKS.md)).

### Checks

1.13.2 → 1.14.0: `cyrius test` 25 suites, 1,521 → 1,620 assertions, the same
number under qemu-aarch64; fuzz 6 → 6; `tests/cli_smoke.sh` 272 → 313;
`tests/integration_smoke.py` 75 → 94 PASS lines (one is skipped where a user may
not make a namespace); LSP smoke 13 → 13; 0 warnings.

### Documentation

- **`docs/guides/usage.md`** showed `'pub fn \1'` as a replacement. NEW is
  literal text in every flavor and always was. The guide also said that no
  flavor has backreferences; `pcre` had them.
- **`Ctrl-z` does not suspend cyim**, as the guides said. Raw mode makes it a
  key.
- The README's build section gave test counts of an old release.
- **Roadmap.** The items this cut closes are gone, and the next lines are
  1.14.x and 1.15.x. cmdit can refuse a repeated flag (`cmdit_once`), which the
  2.0.0 section denied.

## [1.13.2] — 2026-12-10

### Changed

- **cyim-lsp `1.5.4` → `1.5.5`**, its toolchain-pin release onto cyrius 6.7.18. No cyim source
  change. The bundle's code is the same; its sidecar no longer asks for the stdlib's `process`
  module, which neither cyim nor the plugin calls. The three files that only it pulled in
  (`lib/process.cyr`, `lib/process_agnos.cyr`, `lib/process_win.cyr`) are dropped, `cyrius.lock`
  goes from 46 rows to 43, and the host binary from 1,334,384 to 1,313,752 B.
- **Checks, before → after:** host and `--agnos` builds OK → OK, 0 warnings; `cyrius test` 26 suites,
  1,521 assertions → the same; fuzz 6 → 6; `tests/cli_smoke.sh` 272 → 272;
  `tests/integration_smoke.py` passes both times.

## [1.13.1] — 2026-11-11

**The screen scrolls.** Through 1.13.0 cyim had no view. Every frame drew the
buffer from line 0, and the cursor row was clamped to the last text row. So
`j`, `G`, the arrows and the mouse wheel moved the cursor through the file
while the screen stayed on its first screenful, and nothing below it could be
seen. Measured on a 24-row terminal with a 100-line file: `G`, PgDn, 40 `j`s
and 25 Down arrows all left L000–L021 on screen. This cut also adds the vim
scroll keys, fixes BUG-007 and BUG-008 (keys outside CSI's grammar), and
archives the two closed issues.

Audit: [`docs/audit/2026-11-11-1.13.1-audit.md`](docs/audit/2026-11-11-1.13.1-audit.md).

### Fixed — the view follows the cursor

- **Each window has a view, its first line.** The renderer keeps it in step
  with the cursor every frame. When the cursor goes above the view, its line
  becomes the top. When it goes below, the view moves just far enough to put
  it on the bottom row. This is vim's behaviour with `scrolloff=0`.
- **`:sp` and `:vsp`.** The new half opens on the same view and then moves on
  its own. A window that changes buffer (`:e`, `:b`) starts at the top.
- **The mouse wheel works** on terminals that send it as Up / Down arrows on
  the alternate screen, which most do. cyim still does not turn on mouse
  reporting (roadmap § Demand-gated).
- **Cost.** A frame still makes two O(n) scans (the line count and the
  cursor's line), as before. The first line is found by walking back from the
  cursor, and the drawn lines by walking forward from it. On the 1 MB fixture:
  5.6 ms per frame at the top, and 9.4 ms at the end. The same end screen
  drawn by line number would cost 105 ms (`BENCHMARKS.md`).

### Added — scrolling keys

| Key | Does |
|---|---|
| `Ctrl-e` / `Ctrl-y` | View one line down / up |
| `Ctrl-d` / `Ctrl-u` | View and cursor half a view down / up |
| `Ctrl-f` / `Ctrl-b`, `PgDn` / `PgUp` | View a page (its height less two lines) down / up |

- **The cursor moves only when the view leaves it off screen.** It keeps its
  byte column, as `j` / `k` do.
- **Repeating reaches the ends.** `Ctrl-d` and `Ctrl-f` stop scrolling once
  the last line is on the bottom row. After that, `Ctrl-d` keeps moving the
  cursor and `Ctrl-f` jumps it to the last line. `Ctrl-u` and `Ctrl-b` do the
  same at the top. `Ctrl-e` can scroll until the last line is at the top.
- **Modes.** NORMAL, VISUAL and VISUAL_LINE take every scroll key. INSERT
  takes PgUp / PgDn only; `Ctrl-e` and the rest are still typed bytes there.
  The `:` and `/` lines ignore PgUp / PgDn.
- **Height.** Half a view and a page come from the window's height as last
  drawn. `--headless` never draws, so it uses 22 rows, the height of a
  24-row terminal's single window.
- **PgUp / PgDn are decoded** (`ESC [ 5 ~` / `ESC [ 6 ~`, with or without a
  `;<modifier>`). They were swallowed through 1.13.0.
- **Not in this cut:** counts, `zt` / `zz` / `zb` and `scrolloff` (roadmap §
  Demand-gated).

The [keymap reference](docs/guides/keymap.md) § Scrolling has the full rules.

### Fixed — BUG-008: rxvt's `$`-final keys swallowed the next key

rxvt and urxvt send Shift-modified Insert / Delete / Home / End / PgUp / PgDn
as `ESC [ <digit> $`. ECMA-48 makes `$` an intermediate byte, so the sequence
stayed open and the next key became its final byte. In INSERT, Shift-Delete
followed by `x` typed nothing.

- **The fix.** A `$` now ends a CSI when every parameter byte before it is a
  digit. The key then acts as its `~` form: Shift-Delete deletes, and
  Shift-PgUp / PgDn scroll. The rest are swallowed.
- **Why it is safe.** DECRPM, the only standard reply with a `$` before its
  final byte, always has a `;` first, so it still parses whole. It is pinned in
  `tests/feed.tcyr`. cyim sends no query anyway.

### Fixed — BUG-007: F1–F4 opened a line and typed a letter

xterm-style terminals send F1–F4 as SS3, `ESC O P` .. `S`, and the arrows as
`ESC O A` .. `D` in application-cursor mode. cyim decoded only CSI, so F1
arrived as Esc, `O` (open a line above) and a typed `P`.

- **The rule.** `<Esc>O` is also a vim command, so cyim decides by timing. A
  read(2) of the terminal that returns exactly those three bytes is the key. A
  terminal sends a key in one write, while typing produces one read per key.
  F1–F4 are swallowed, and `ESC O A` .. `D` move like the arrows. Any other
  final byte stays three keystrokes.
- **`--headless` never decodes SS3,** even when a read is exactly the three
  bytes. An agent's `<Esc>O` is always the command.
- **The risk taken.** If the editor is busy (re-highlighting a large file
  takes about 0.25 s) while a human types exactly Esc, `O`, `P` and pauses,
  the keys can queue into one read and be swallowed as F1. The keys are lost;
  no other command runs.
- **New:** `editor_feed_ss3(s, buf, len)`, which only the interactive loop's
  terminal reads call. It is not called on agnos, whose keyboard channel is
  not a read(2).

### Changed

- **Render walks line starts.** New in `src/buffer.cyr`:
  `buf_next_line_start` and `buf_prev_line_start`. New in `src/render.cyr`:
  `render_build_line_at` / `render_build_line_crlf_at`, which take a line's
  start offset. `render_build_line` and `render_build_line_naked` wrap them,
  so the bounds arithmetic is still in one place. The by-number path is one
  call deeper, measured at +3–9 % on `render_build_line_80c_x1000`; the frame
  loop does not use it. `render_line` had no callers left and is removed.
- **A line buffer bounded by a bare literal.** `_render_leaf` passed `8192`
  beside its `var out[8192]`, the 1.8.5 finding's shape. It now passes
  `RENDER_LINE_BUF`.
- **Records.** A Window is now 88 bytes, with `top` at offset 80. The editor
  state is 256 bytes, adding `view_top` at 240 and `view_rows` at 248 for the
  tree-less `render_frame` path. ADR 0004's frozen surface is unchanged:
  neither record is part of it.
- **Lint.** Two lines in `tests/feed.tcyr` raised the untracked-deferral rule's
  known false positive ("follow-up" meaning a prefix key's second byte). They
  are marked `#skip-lint`, so lint is back to 0 untracked deferrals.

### Docs

- **Issues archived.** `docs/development/issues/` held two issues closed long
  ago: the LSP smoke handshake (closed at 1.9.1) and the `--batch` /
  `--expect-N` diagnostics (closed at 1.12.0). Both were re-verified against
  this build and moved to `issues/archive/`. The original commands give the
  closed behaviour, and `cyrius smoke` is 13 / 0 behind its CI gate. Every link
  to them was updated: in the roadmap, the 1.12.x closeout, the proposal, two
  code comments and this file. The archived 4 KB-cap issue's `../roadmap.md`
  links had been broken since it was archived; they are fixed too.
- **Guides.** The keymap reference has a new § Scrolling, and its SS3 and rxvt
  notes are rewritten. The usage guide covers scrolling and BUG-009, and its
  F1 troubleshooting entry is replaced.
- **Roadmap.** BUG-007 and BUG-008 are removed, and BUG-009 is filed. Two
  demand-gated rows are new: mouse reporting, and `zt` / `zz` / `zb` / counts
  / `scrolloff`. The window-geometry watch item goes to 2.
- **BUG-009 (new, open).** Text past the window's width cannot be seen: lines
  are cut, nothing scrolls sideways, and `$` on a long line takes the cursor
  off the right edge. It is planned for 1.14.x with `:set tabstop`, since both
  need a column model.

### Tests

- **`tests/scroll.tcyr`** (new, 97 assertions):
  - the follow rule and both line walks, with the walks checked against
    `buf_pos_of_line` on every line and byte of a fixture;
  - view state with and without a window tree, and the height from the layout
    or the default;
  - every scroll key's rule and both ends, the byte column, and a file that
    fits on one screen;
  - PgUp / PgDn in every mode, including the command and search lines;
  - VISUAL, and splits.

  Mutation-tested three ways: a frozen `view_follow`, no page-end rule, and no
  command-line guard.
- **`tests/render.tcyr`** (+3): drawing by line start is byte-identical to
  drawing by line number, on every line of a highlighted fixture.
- **`tests/feed.tcyr`** (66 → 100): BUG-008 in INSERT and NORMAL, the
  other `$` keys, both DECRPM shapes, and a split read. BUG-007: F1–F4, the
  four arrows, INSERT, and the cases left to `editor_feed` (an unknown final,
  wrong lengths, a CSI, a carried ESC). Each half is mutation-tested two ways.
  PgUp / PgDn left the "swallowed whole" group.
- **`tests/integration_smoke.py`** (70 → 75 PASS lines):
  - 11 view checks on a real 24 × 80 PTY: `G`, `gg`, PgDn / PgUp, `40 j`,
    Up / Down arrows, `Ctrl-d` / `Ctrl-u` and `Ctrl-f` to the end, each
    checking the lines on screen and the cursor's row. 8 of the 11 fail
    against 1.13.0.
  - F1 as one write, the same three bytes typed, `ESC O B`, rxvt
    Shift-Delete, and a `--headless` read of exactly `ESC O P`.
- **`tests/perf.bcyr`:** three view benches (`BENCHMARKS.md` § v1.13.1).
- **Totals.** `cyrius test`: 24 → **25** suites, 1387 → **1521** assertions,
  0 failures, the same under `--aarch64`. `cyrius fuzz`: 6 / 6.
  `tests/cli_smoke.sh`: 272 / 0. `cyrius smoke`: 13 / 0. The agnos
  full-screen QEMU run (`scripts/agnos-fullscreen-test.py`) passes.

### Binary

`CYRIUS_DCE=1`:

| Target | 1.13.0 | 1.13.1 |
|---|---:|---:|
| x86_64 Linux | 1,088,496 B | **1,092,720 B** (+4,224) |
| agnos | 1,064,400 B | **1,072,720 B** (+8,320) |
| aarch64 Linux | 1,551,240 B | **1,551,360 B** (+120) |

## [1.13.0] — 2026-10-31

**A failed write to stdout is now exit 7.** This opens the 1.13.x line, input
and output. Through 1.12.3 the CLI never checked its stdout writes:
`cyim --grep x f > /dev/full` exited 0, meaning "matches printed", having
printed nothing, and `--wc` and `--dry-run` did the same. Found by the 1.12.x
closeout review (CR-4).

Audit: [`docs/audit/2026-10-31-1.13.0-audit.md`](docs/audit/2026-10-31-1.13.0-audit.md).

### Added — exit code 7

**When it fires:** a verb that would have exited 0 could not write its stdout
output: the `--grep` / `--grepfiles` matches, the `--wc` report, the
`--dry-run` diff, `--help` or `--version`.

- **On stderr:** `cyim <verb>: could not write to stdout`.
- **Any file edit did happen.** For example, `--write --wc > /dev/full` saves
  the file and exits 7, because only the report was lost.
- **A verb's own failure code wins.** Exit 7 replaces only a success. Under
  `--dry-run`, an `--expect` miss is still 6.
- **A closed pipe is unchanged.** It still ends the verb with SIGPIPE, as for
  any filter, so `cyim --grep x f | head -1` stays quiet. Exit 7 is for errors
  such as a full disk, EIO, or a closed stdout.
- **No existing code changed meaning.** `~/.local/bin/cyim-edit`, which mirrors
  the exit codes, needs to learn 7.

### Changed

- **One checked writer.** Every stdout write in the CLI goes through
  `_cli_out`, which writes all the bytes (looping on short writes) and records
  a failure. Every verb returns through `_cli_finish` at the dispatch, so a
  verb added later inherits both. `--wc` no longer uses `fmt_int`.
- **Success output is byte-identical to 1.12.3.** Compared against a 1.12.3
  build on `--help`, `--grep` (with and without `--context`), `--grepfiles`,
  `--dry-run` and `--write --wc`.
- **Docs.** The usage guide, README and `CLAUDE.md` § Consumers list exit 7.
- **Roadmap.** The roadmap's 1.13.x line is now "input and output": this cut,
  then BUG-007 / BUG-008 and bracketed paste. The stdout item moved there from
  Maintenance.

### Tests

`tests/cli_smoke.sh`: 255 → **272** cases.
- **Exit 7 for each verb:** `/dev/full` for `--grep`, `--grepfiles`,
  `--grep --context`, `--write --wc`, `--dry-run`, `--help` and `--version`,
  and a closed stdout for `--grep`.
- **Paths that must not change:** no match is still 1; `--write` without `--wc`
  is still 0; an `--expect` miss is still 6; normal output is still 0 with
  `FILE:N:LINE`.
- **Fail before the fix:** 9 of them fail against 1.12.3.

`cyrius test` is unchanged at 1387.

### Binary

`CYRIUS_DCE=1`:

| Target | 1.12.3 | 1.13.0 |
|---|---:|---:|
| x86_64 Linux | 1,088,456 B | **1,088,496 B** (+40) |
| agnos | 1,064,368 B | **1,064,400 B** (+32) |
| aarch64 Linux | 1,551,200 B | **1,551,240 B** (+40) |

## [1.12.3] — 2026-10-31

**Line-addressed edits, and the closeout for the 1.12.x line.** This adds
`--replace-lines` and `--batch-lines`, § 1 of agnos's
[2026-08-29 proposal](docs/development/proposals/2026-08-29-line-anchored-and-cyrius-aware-edits.md)
and the last item scheduled for 1.12.x. It also runs the 11 CLAUDE.md
closeout steps over 1.12.0 – 1.12.3, as the line's last patch.

Audit: [`docs/audit/2026-10-31-1.12x-closeout.md`](docs/audit/2026-10-31-1.12x-closeout.md).

### Added — `--replace-lines A:B <new-file|-> <file> --expect-first=<line A>`

Replace lines A to B (1-based, inclusive) with the new file's contents, or
with stdin when the new file is `-`. The filer's case was 25 identical
`return 0 - 1;` lines in one file: `--replace` could not tell them apart, and
widening the anchor made consecutive pairs overlap.

```sh
cyim --replace-lines 138:149 - elf.cyr --expect-first='            if (p_offset < 0) {' < new.txt
```

- **The guard is mandatory.** `--expect-first` must equal line A exactly, or
  the edit is refused (exit 6) and the message quotes what line A is. An
  earlier edit that shifted the file therefore cannot send this one to the
  wrong lines. `--expect-first=` (empty) asserts an empty line.
- **NEW is lines.** A missing final newline is added, so the next line is not
  joined on. The exception is a range through a last line that has no newline,
  where NEW goes in as given. An empty NEW deletes the lines.
- **Errors.** Past the end of the file: exit 4, naming the line count.
  Anything but `A:B` with `1 <= A <= B`: exit 2. Missing `--expect-first`:
  exit 2.
- **Modifiers.** `--wc`, `--expect` / `--expect-not` and `--dry-run` work as
  on the other verbs.

### Added — `--batch-lines <file>`

N line ranges in one call. Stdin carries NUL-separated triples,
`A:B\0FIRST\0NEW\0`.

- **Resolved against the original.** Every range refers to the original file,
  so the order of the triples does not matter.
- **No overlaps.** Overlapping ranges are refused (exit 2) and both triples
  are named.
- **Checked like `--expect-first`.** Each FIRST must equal its line A.
- **Atomic.** Everything is checked before anything is written, and the file
  is saved once.
- **Failures name `triple K/N`.**
- **Why a new verb.** The proposal suggested line pairs inside `--batch`.
  `--batch` applies its pairs one after another to the evolving text, while
  these ranges must all refer to the original, so mixing the two in one stream
  would give one verb two meanings.

### Changed — one parser for the shared modifiers (closeout refactor)

The 1.12.x line added `--dry-run` and `--expect` handling to every writing
verb. By 1.12.3, eight parsers each spelled out `--wc[=l|=long]`, `--dry-run`,
`--expect=` and `--expect-not=`, with their duplicate checks. That is far past
CLAUDE.md's third-instance trigger.

- **`_cli_parse_mods`** now handles all four into one 48-byte record. Each
  parser keeps only its own flags: `--expect-N`, `--regex`, `--all`,
  `--expect-first`.
- **Size:** −259 / +120 lines across `src/cli.cyr` and `src/main.cyr`, and
  4,096 B off the x86_64 binary.
- **Nothing changed for callers.** The messages and exit codes are identical,
  and all 245 CLI smoke cases at that point pass unchanged.

### Fixed — found by the closeout review

An independent review of the whole 1.12.x CLI diff, confirmed by running each
case:

- **A read error loaded as an empty or truncated file** (`src/buffer.cyr`,
  `buf_load_file`).
  - **The cause.** `read()` failing ended the load like end-of-file, and
    returned the bytes read so far as success.
  - **Directories.** A directory, which opens read-only but fails on read,
    loaded as empty. So `cyim --replace-lines 1:2 sub f --expect-first=a`, with
    `sub` a directory, took it as an empty NEW, deleted lines 1–2 and exited 0.
    `--replace-files old sub f` deleted OLD the same way. That path predates
    1.12.
  - **Mid-file I/O errors.** An error part way through a read gave a
    truncated buffer, which a replace verb could then have saved over the whole
    file.
  - **The fix.** A read error is now a failed load: exit 3 on the CLI, an error
    on `:e`. `tests/roundtrip.tcyr` +1, which fails on 1.12.2.
- **`--write --dry-run` misjudged its target.**
  - **An existing file it could not read** counted as missing, so it was diffed
    from empty with a diff `patch` will not apply.
  - **A missing file with empty stdin** exited 1, "would change nothing",
    although the real write creates the file.
  - **A directory** produced a diff where the real write fails.
  - **The fix.** The target is now checked with `stat`. A missing file always
    counts as a change. A directory, device or FIFO is refused (exit 3), and so
    is an unreadable file (exit 3).
- **A dry-run diff could not be applied to a path with a space.** The `---` /
  `+++` lines now end the path with a tab, where GNU diff puts its timestamp.
  `patch` reads the name up to the tab.
- **Not fixed, recorded instead.** `--dry-run`, `--grep` and `--wc` ignore a
  failed write to stdout, so `… --dry-run > /dev/full` exits 0. Every exit code
  already means something else on these verbs, so the fix needs a contract
  decision first. It is a roadmap maintenance item.
- **Documented.** On a CRLF file, `--expect-first` must include the `\r`
  (`$'a\r'`). The mismatch message shows it as `?`, like any control byte.

`tests/cli_smoke.sh` +10 for these.

### Changed — docs and `--help`

- **One name for the verb list.** `--help` now names the *writing verbs*
  once, and `--wc`, `--expect` / `--expect-not` and `--dry-run` refer to it,
  in place of verb lists that had drifted. `--expect-first` is listed.
  README's modifier table and `CLAUDE.md` § Consumers use the same wording.
- **`CLAUDE.md` § Consumers lists surfaces 7 and 8.** It used to say "Six CLI
  surfaces" and never listed `--replace-files` or `--grepfiles`. They are now
  named as the file-sourced and multi-file forms of the replace and grep verbs.
- **Usage guide** (`docs/guides/usage.md`): both new verbs, the exit-code
  table, and a note on the `printf` octal trap when building NUL-separated
  input. In `printf '…\0002:2…'`, `\0002` is one escape, byte 0x02, not a
  NUL and then `2`. The smoke test fell into exactly that while it was being
  written.

### Closeout results

- **Benchmarks.** These are the first absolute numbers since 1.8.6. The host
  was idle, at load 0.7–0.9, so they are a real baseline, recorded as the
  current table in [`BENCHMARKS.md`](BENCHMARKS.md).
  - **Highlighting is 7 % faster** (vyakarana 2.10.0).
  - **`render_build_line` is 16 % slower.** Alternating 1.10.1, 1.11.0 and
    1.12.3 on the same host puts the whole step at 1.11.0, whose render changes
    were BUG-005 and BUG-006, plus the 6.7.9 toolchain. That is about 20 ns per
    line, about 1 µs per frame. Recorded, not pursued.
  - **Everything else is within 2.5 %.** The "+5.5 % search" measured under
    load at 1.11.2 was noise.
- **Dead code.** The floor is still 27 functions, each with a caller. No
  unused globals.
- **Security re-scan.** No shell-out. No constant-offset overrun in 136 fixed
  buffers. Every message buffer matches `CLI_MSG_CAP`.
- **AGNOS.** The full-screen QEMU test passes at 1.12.3.
- **Downstream.** `agnoshi` 2.0.3 and `aethersafha` 0.17.7 still do not
  reference cyim.

### Tests

- **`tests/cli_smoke.sh`:** 201 → **255** cases.
  - 44 cover the line verbs: every exit code, the newline rules, the
    empty-line guard, out-of-order and identical-line batches, overlaps, and
    `--dry-run`.
  - 10 cover the review fixes.
- **`tests/integration_smoke.py`** gains a random model check. It runs 300
  cases of `--replace-lines` and `--batch-lines` against an independent Python
  model:
  - empty lines, tabs and random final newlines;
  - batches sent in shuffled order;
  - invalid edits, which must exit 4 / 6 / 2 and leave the file byte-identical.

  Mutation-tested: a newline added at a no-newline end, and an overlap check
  that misses ranges that only touch, each fail it.
- **`cyrius test`:** 24 suites, 1386 → **1387** assertions (the loader test),
  the same under qemu-aarch64. Fuzz 6 / 6.

### Binary

`CYRIUS_DCE=1`:

| Target | 1.12.2 | 1.12.3 |
|---|---:|---:|
| x86_64 Linux | 1,078,472 B | **1,088,456 B** (+9,984) |
| agnos | 1,054,392 B | **1,064,368 B** (+9,976) |
| aarch64 Linux | 1,483,872 B | **1,551,200 B** (+67,328) |

**About the aarch64 jump.** The aarch64 image grows by +10,624 B of code and
+1,792 B of data. It also crosses a boundary: the code segment passed 1 MiB, so
the 64 KiB-aligned data segment's file offset moved from `0x100000` to
`0x110000`. Separately, aarch64 dead-code elimination blanks unreachable
functions in place but does not compact them ("compaction declined"), so that
image always carries all 769 of them. The line verbs add about 13.8 KB; the
modifier refactor takes 4,096 B off.

## [1.12.2] — 2026-10-31

**`--dry-run` on every writing verb.** `--write`, `--batch`, `--replace`,
`--replace-all`, `--replace-files` and `--replace-files-all` can now show
what an edit would do as a unified diff, and write nothing. This is § 2 of
agnos's
[2026-08-29 proposal](docs/development/proposals/2026-08-29-line-anchored-and-cyrius-aware-edits.md):
until now the only way to see a `--replace-all`'s effect was to run it.

Audit: [`docs/audit/2026-10-31-1.12.2-audit.md`](docs/audit/2026-10-31-1.12.2-audit.md).

### Added — `--dry-run`

```sh
cyim --replace-all --dry-run 'TODO_v1' 'TODO_v2' src/foo.cyr > change.diff
patch -p0 < change.diff            # the same edit, after review
```

- **Exit 0:** the edit would change the file, and the diff is on stdout.
- **Exit 1:** it would change nothing, and nothing is printed. This is
  `--grep`'s convention for "nothing to show", so
  `cyim --replace --dry-run … && cyim --replace …` applies only an edit that
  does something. Exit 1 used to mean only "save failed" on these verbs, and a
  dry run never saves.
- **A dry run fails where the edit would:**
  - OLD not found (4), not unique (5) and `--expect-N` (6) are checked first;
  - `--expect` / `--expect-not` are checked on the result that would have been
    saved (6), and the diff is still printed;
  - `--wc` is refused (2), because stdout is the diff.
- **`--write --dry-run` to a path that does not exist** diffs from empty and
  creates nothing.

### Added — `src/diff.cyr`

A unified diff of two buffers, in the GNU `diff -u` shape that `patch -p0`
applies:
- `--- FILE` / `+++ FILE`;
- hunks with three lines of context, merged across up to six unchanged lines;
- an empty side starting at the line before the change, and counts of 1 left
  out;
- `\ No newline at end of file`;
- deletions printed before insertions.

**Where it comes from.** It is adapted from sit's `src/diff.cyr` (sit 1.13.0,
GPL-3.0-only): the line split with its final-newline flag, and Myers' greedy
search with a per-depth trace. It differs in three ways:
- **Trimming.** Common leading and trailing lines are trimmed first.
- **No refusal past the cap.** At edit distance 1024, sit refuses. Here it
  falls back to a diff that still applies: line for line when both sides of
  the changed region have the same number of lines, which is a replace-all of
  a one-line OLD; otherwise one replacement region.
- **It writes into a buffer,** so it can be tested.

**Measured** on a 100,000-line, 2.4 MB file:

| Edit | Time | Notes |
|---|---:|---|
| One change, `--dry-run` | 0.20 s | |
| 2,000 scattered changes, `--dry-run` | 0.22 s | 2,000 hunks, past the cap |
| The same replace-all, written | 0.14 s | |

Peak RSS was 45 MB. Each time is the minimum of three runs at load ≈ 5.5 on
16 cores.

### Changed

- **`--help`, the usage lines, `CLAUDE.md` § Consumers, the usage guide and
  README** document `--dry-run`. Exit code 1's row now includes it.
- **The CI fuzz step's comment** lists all six harnesses.

### Tests

- **`tests/diff.tcyr`** (new, 23 assertions) pins the exact output:
  - context, edits at the top and bottom, and both empty sides;
  - the final-newline marker;
  - deletions before insertions;
  - the merge boundary at 6 and 7 unchanged lines;
  - all three shapes past the cap.
- **`fuzz/diff.fcyr`** (new) is the round-trip property: applying the diff to
  the old text gives the new text, byte for byte.
  - **The applier is strict.** Every context and deletion line must match, and
    each hunk must use exactly its header's counts.
  - **400 pairs.** Lines repeat from a small alphabet, final newlines are
    random, and 40 large rounds of distinct lines go past the cap down both
    fallback paths.
  - **Mutation-tested.** Four seeded bugs fail the fuzz. Three that still
    produce applicable diffs fail `tests/diff.tcyr`.
  - **The mutation testing caught the harness itself.** Its first version drew
    edits from the generator's low bits, which in a power-of-two LCG alternate,
    so the large rounds never reached the fallback.
- **`tests/cli_smoke.sh`:** 172 → **201** cases.
  - `--dry-run` on all six verbs.
  - Every failure exit code under it.
  - The `--expect` miss that still prints the diff, the `--wc` and duplicate
    refusals, and a dry run to a new file creating nothing.
  - A round-trip through GNU `patch` that must equal the real edit, on a file
    whose last line has no newline.
- **Totals:** `cyrius test` is 23 → **24** suites and 1363 → **1386**
  assertions, the same under qemu-aarch64. `cyrius fuzz` runs 5 → **6**
  harnesses.

### Binary

`CYRIUS_DCE=1`:

| Target | 1.12.1 | 1.12.2 |
|---|---:|---:|
| x86_64 Linux | 1,065,688 B | **1,078,472 B** (+12,784) |
| agnos | 1,041,600 B | **1,054,392 B** (+12,792) |
| aarch64 Linux | 1,483,376 B | **1,483,872 B** (+496) |

## [1.12.1] — 2026-10-31

**`--expect` / `--expect-not` on the replace verbs.** `--write` and
`--batch` have had this post-save assertion. Now `--replace`, `--replace-all`,
`--replace-files` and `--replace-files-all` have it too, so a single edit can
check the file it produced, not only the match count before it. This is
proposal § 3 of agnos's
[2026-08-29 proposal](docs/development/proposals/2026-08-29-line-anchored-and-cyrius-aware-edits.md).

Audit: [`docs/audit/2026-10-31-1.12.1-audit.md`](docs/audit/2026-10-31-1.12.1-audit.md).

### Added

```sh
cyim --replace --expect-1 --expect-not='old_name(' 'old_name(' 'new_name(' src/api.cyr
```

- **Semantics are those of `--write` and `--batch`:**
  - checked on the saved result;
  - `<pat>` is a literal substring, even under `--regex=`;
  - a miss exits 6, and the file stays saved;
  - `--expect` and `--expect-not` share one slot, so a second of either exits 2;
  - an empty pattern exits 2.
- **`--expect-N` / `--expect-1` stay a separate slot**, checked before anything
  is written, so the two compose: a count going in and a shape coming out.
- **After an `--expect-N=0` no-op** (nothing to replace, nothing written), the
  assertion is checked on the unchanged file.
- **`--wc` prints only when the assertion holds**, as on `--write`.

### Changed

- **One implementation.** `_cli_parse_expect` and `_cli_check_expect` in
  `src/cli.cyr` replace the inline copies in `--write` and `--batch`, and serve
  all six verbs. A third copy, for `run_replace`, would have been CLAUDE.md's
  third-instance trigger. The `--write` and `--batch` messages are
  byte-identical.
- **Usage lines** for the four replace verbs list the new flags.
- **`--help`** lists the replace verbs under `--expect` / `--expect-not`. It now
  also lists `--replace-files[-all]` under `--expect-N` / `--expect-1`, which
  those verbs have always accepted.
- **Argument parsing edge case.** An OLD or NEW that starts with `--expect=` or
  `--expect-not=` is now read as the modifier, like `--expect-N=` and
  `--regex=` already were.

### Tests

`tests/cli_smoke.sh`: 152 → **172** cases, across all four replace verbs.
They cover:
- both polarities, holding and missing;
- the file staying saved after a miss;
- the flag before the positionals;
- `--expect-1` and `--expect` together;
- the shared-slot duplicate and the empty pattern, both refused before anything
  is written;
- the `--expect-N=0` no-op, both ways;
- `--wc` silent on a miss;
- a literal `--expect` under `--regex=ere`.

Against 1.12.0, 16 of the 20 fail. The other four pin behaviour 1.12.0 already
had. `cyrius test` is unchanged at 1363.

### Binary

`CYRIUS_DCE=1`:

| Target | 1.12.0 | 1.12.1 |
|---|---:|---:|
| x86_64 Linux | 1,061,776 B | **1,065,688 B** (+3,912) |
| agnos | 1,037,688 B | **1,041,600 B** (+3,912) |
| aarch64 Linux | 1,483,560 B | **1,483,376 B** (−184) |

## [1.12.0] — 2026-10-31

**Agent CLI failures say what failed.** This opens the 1.12.x line, agent
verbs round two, and closes agnos's
[diagnostics issue](docs/development/issues/archive/2026-08-29-batch-and-expect-diagnostics.md):
- `--batch` names the failing pair;
- count failures report the count they found;
- "OLD not found" asks whether the edit is already applied.

The exit codes are unchanged; they are the contract.

Audit: [`docs/audit/2026-10-31-1.12.0-audit.md`](docs/audit/2026-10-31-1.12.0-audit.md).

### Changed — failure messages

| Failure | Through 1.11.2 | 1.12.0 |
|---|---|---|
| `--batch`, OLD missing (exit 4) | `pair OLD not found in file` | `pair 3/3: OLD not found in file: "NOPE"` |
| `--batch`, OLD not unique (exit 5) | `pair OLD not unique — use --all or specify more` | `pair 2/5: OLD occurs 3 times — not unique; use --all or specify more: "x"` |
| `--expect-N` mismatch (exit 6) | `--expect-N count mismatch` | `--expect-N count mismatch: expected 3, found 1` |
| `--replace`, OLD not unique (exit 5) | `OLD occurs more than once — not unique. …` | `OLD occurs 2 times — not unique. …` |
| OLD missing, NEW in place (exit 4) | `OLD not found in FILE` | `OLD not found in FILE (NEW already present — already applied?)` |

- **The `--batch` quote** is the start of the pair's OLD:
  - its first line, at most 60 bytes, ending in `...` when shortened;
  - a cut never splits a UTF-8 character;
  - it goes through darshana's sanitizer with tabs kept, so an ESC in the
    caller's OLD shows as `?`.
- **The "already applied?" hint** fires only when NEW is a literal and is in
  the file the way a finished edit leaves it: exactly once for `--replace` and
  `--batch`, at least once for `--replace-all` and `--batch --all`. A regex
  NEW can hold group references, so it is not searched for. An empty NEW (a
  deletion) never hints.
- **Implementation.** Each message is built in one 512-byte buffer
  (`CLI_MSG_CAP`) and written with one `write(2)`.
- **The exit-code half of the issue's third ask is not done.** A distinct exit
  code for "already applied" would change what scripts see where they get 4
  today, so it is a 2.0.0 decision.

**If you match stderr text:** two phrases changed. `--batch`'s
`pair OLD not found` now reads `pair K/N: OLD not found`, and `--replace`'s
`occurs more than once` now reads `occurs N times`. `OLD not found in FILE`,
`count mismatch` and `not unique` still appear as before.

### Tests

- `tests/cli_smoke.sh`: 128 → **152** cases. The new cases assert each
  message's content next to its unchanged exit code.
  - Of the first 22, the 11 content checks fail against the 1.11.2 messages.
    The other 11 pin exit codes, file content and hints that must not appear.
  - Two more cover the excerpt's UTF-8 cut. They are mutation-tested: removing
    the back-up fails both.
- The harness now computes its "total" from the cases it ran, instead of
  printing a fixed 128.
- `cyrius test` is unchanged at 23 suites, 1363 assertions. The CLI is built
  only through `src/main.cyr`, so its tests are the shell smoke.

### Binary

`CYRIUS_DCE=1`:

| Target | 1.11.2 | 1.12.0 |
|---|---:|---:|
| x86_64 Linux | 1,061,696 B | **1,061,776 B** (+80) |
| agnos | 1,037,616 B | **1,037,688 B** (+72) |
| aarch64 Linux | 1,483,480 B | **1,483,560 B** (+80) |

## [1.11.2] — 2026-10-31

**Closeout for the 1.11.x line** — and the first since 1.9.3, because 1.10.x
shipped without one. All 11 CLAUDE.md closeout steps ran. The code review found
six defects, and five are fixed here with regression tests:
- arrows ignored the mode and any pending prefix;
- the picker overlay broke on short terminals;
- the status row was not bounded by the terminal width;
- the status line leaked a buffer every frame;
- an `epoll_wait` error could spin the main loop.

The sixth, rxvt's `$`-final keys, is filed as BUG-008. A test that failed
whenever it was run from an interactive terminal is fixed too. The `--agnos` /
`--aarch64` builds and the qemu-aarch64 suite are now CI gates.

Audit: [`docs/audit/2026-10-31-1.11x-closeout.md`](docs/audit/2026-10-31-1.11x-closeout.md).

### Fixed — arrows are keys, dispatched by mode

Through 1.11.1 the decoder applied an arrow with `motion_apply` directly. That
function has no mode guard and never sees the pending prefix. The comment above
the call said "motion_apply guards by mode / state", which was not true. Three
effects, all present since 1.9.3 or earlier:
- **On the `:` and `/` lines**, an arrow moved the buffer cursor underneath.
  A search then started from the moved position.
- **A pending prefix survived an arrow.** `g <Down> g` completed as `gg` and
  jumped to the top. `Ctrl-W <Left> j` ran `Ctrl-W j`. `m <Down> a` set the mark
  at the moved position.
- **Every modified arrow went the same way** (Ctrl-, Shift-, Alt-arrows),
  because 1.11.0 decodes them as arrows.

Arrows now reach `editor_step` as `KEY_UP` / `KEY_DOWN` / `KEY_RIGHT` /
`KEY_LEFT` (257–260), the way Delete became `KEY_DELETE` at 1.11.0:
- In NORMAL, VISUAL and INSERT they are the `h` / `j` / `k` / `l` motions.
- On the command and search lines they are swallowed.
- After `Ctrl-W` they navigate windows, as in vim.
- After `g`, `m` or `'` they cancel the prefix, like any unmatched follow-up key.
- The picker's Up / Down handling moved into the same dispatch.

`tests/feed.tcyr` +14 assertions; six fail against 1.11.1.

### Fixed — the picker overlay on short terminals

`_render_list_overlay` always reserved 10 rows. Since 1.10.0 the terminal can
be as short as 2 rows, and then the overlay's rows fell at or above row 0, where
`tty_move` refuses to go. On a 6-row terminal with 10 or more references, five
items were drawn wherever the cursor happened to be, including the highlighted
selection. The height is now `_render_list_height(rows, count)`: at most 10, and
at most `rows - 1`. `tests/render.tcyr` +5.

### Fixed — the status row could be wider than the terminal

The normal bottom row wrote the mode tag, the full path, ` [+]` and up to
1 KiB of plugin segments with no width bound. On the last row, anything wider
than the terminal autowraps and scrolls the screen every frame, which also puts
the cursor on the wrong line. Measured: 89 bytes on a 40-column terminal. A long
path always did this. Since 1.10.0, narrower live widths make it much easier to
hit. The row is now composed by `_render_status_compose` and capped at the
terminal width (and the 1 KiB scratch), then written through the sanitizer,
which never makes text longer. `tests/render.tcyr` +5, mutation-tested: without
the cap they get 89 for 40.

### Fixed — a buffer leaked on every frame

`render_status` called `buf_new()` on every frame for the plugin segments. That
is 128 bytes of bump allocation that is never reclaimed, so every keystroke cost
128 bytes for the life of the session. The segments now use one buffer, cleared
each frame. Present since 1.3.5.

### Fixed — an `epoll_wait` error could spin the main loop

Any negative return from `epoll_wait` was treated as EINTR: no keys, loop again.
A persistent error, such as EBADF, would have redrawn the frame as fast as the
CPU allows. Any error other than EINTR now gives the resize watch up and falls
back to the plain blocking read, the path the editor already takes when the
watch cannot be opened. No test covers it, because an epoll error cannot be
injected from outside the process.

### Fixed — `tests/render.tcyr` failed when run from a terminal

The `_query_winsize` group assumed fd 0 is never a TTY under `cyrius test`.
`cyrius test` passes stdin through, so the group failed 3 assertions whenever
someone ran it interactively. `_query_winsize_fd(fd, …)` is split out, and the
test asks `/dev/null`. It now passes the same way inside a 50 × 132 pty.

### Changed — the cross-targets are CI gates

A new `cross-targets` job builds `--agnos` and `--aarch64` with `CYRIUS_DCE=1`,
then runs `cyrius test --aarch64` under qemu-user. Both cross-target breakages
in cyim's history were found late:
- the `--agnos` build was broken until 1.8.1;
- `:e` was broken on aarch64 through 1.10.1.

The suite takes about 15 s under qemu on a loaded host.

### Changed — comments that described code that never shipped

- `src/main.cyr`'s header said "three command-line shapes", listed five, and
  omitted the agent verbs. It also described darshana as termios + ANSI + cursor
  and counted four `:lsp-*` commands. There are six.
- `src/plugin.cyr`, `src/render.cyr` and `src/plugins/trailing_ws.cyr`
  described diagnostics painted in the buffer view: gutter glyphs, inline marks,
  "lands at v1.4.0". That never shipped. Users see diagnostics only as
  status-line counts. The comments now say so, and painting them is recorded in
  the roadmap as demand-gated.

### Changed — the roadmap holds open work only

`docs/development/roadmap.md` goes from 843 lines to 381. Shipped-milestone
tables, per-cycle sections, closed bugs and fourteen "Last updated" narratives are
gone: CHANGELOG already records all of it. What remains is organized by version line:

- 1.12.x agent verbs, from agnos's 2026-08-29 issue and proposal, neither
  listed before;
- 1.13.x keyboard input and paste;
- 1.14.x commands cyim accepts but does not carry out;
- a maintenance track, 2.0.0 (the CLI and plugin-ABI decisions only a major
  can take), and 2.x;
- demand-gated, blocked-upstream and watch-list items.

Pointers in `src/lang.cyr`, architecture note 002 and `state.md` follow the new
section names.

### Closeout results

- **Dead code:** the floor is 27 cyim-side functions unreachable from `main`,
  the same as 1.9.3. Every one has a caller in a test or fuzz harness. No
  top-level global is unused.
- **Refactor:** nothing to consolidate in 1.10.x or 1.11.x. The start-up block
  shared by `run_headless` and `run_editor` has only two copies, below the
  third-copy threshold, and predates 1.9.3.
- **Security re-scan:** no shell-out, and no access past any of the 103
  fixed-size buffers in `src/`, `tests/` and `fuzz/`. Every new raw syscall
  number is one cyrius renumbers on aarch64, or sits inside an agnos-only
  block.
- **AGNOS:** `scripts/agnos-fullscreen-test.py` passes on the real kernel under
  QEMU.
- **Downstream:** neither `agnoshi` nor `aethersafha` references cyim yet.

### Tests

- `cyrius test`: 23 suites, **1338 → 1363** assertions, 0 failures. The same
  totals under qemu-aarch64.
- `tests/feed.tcyr` 52 → 66 and `tests/render.tcyr` 84 → 95. The rest is
  unchanged.
- Fuzz 5 / 5, CLI smoke 128 / 0, LSP smoke 13 / 0, and the integration smoke
  passes on both the debug and DCE builds.

### Binary

`CYRIUS_DCE=1`:

| Target | 1.11.1 | 1.11.2 |
|---|---:|---:|
| x86_64 Linux | 1,057,560 B | **1,061,696 B** (+4,136) |
| agnos | 1,033,480 B | **1,037,616 B** (+4,136) |
| aarch64 Linux | 1,483,440 B | **1,483,480 B** (+40) |

The aarch64 figure suggests the code itself grew by about 40 B. The x86_64 and
agnos images grow by one 4 KiB page more than that.

### Benchmarks

**Not a re-baseline.** The host was shared, at load average ≈ 20 on 16 cores,
and every workload ran about 2× slower than at 1.9.3, pure memory fills
included. The comparison below is three alternating rounds of 1.10.1 (at its
own pin, 6.6.2) and 1.11.2 under the same load. The 1.9.3 toolchain is no
longer installed. Each value is the median of the three per-run minimums.

| Bench | 1.10.1 | 1.11.2 | Δ |
|---|---:|---:|---:|
| `buf_fill_10MB` | 248.1 ms | 237.2 ms | −4 % |
| `buf_move_10K_cycles_10MB` | 92.7 ms | 90.6 ms | −2 % |
| `search_forward_10MB_worst_case` | 223.7 ms | 236.0 ms | **+5.5 %** |
| `search_forward_10MB_worst_case_ic` | 339.8 ms | 344.7 ms | +1.5 % |
| `render_build_line_80c_x1000` | 590 µs | 662 µs | +12 % |
| `highlight_buf_1MB_cyrius` | 644.8 ms | 580.3 ms | **−10 %** |

- **Search:** the ranges do not overlap (222.6–226.5 against 233.3–240.0 ms),
  but neither `src/search.cyr` nor `src/buffer.cyr` changed since 1.10.1. That
  points at the toolchain move (6.6.2 → 6.7.18), not at cyim.
- **Render:** the run ranges overlap almost completely (384–644 against
  360–680 µs). If any of the change is real, it is at most about 0.05 µs per
  line.
- **Highlighting:** the gain is vyakarana 2.10.0, as measured at 1.11.1.
- **The baseline itself** is carried in the roadmap as a maintenance item.

## [1.11.1] — 2026-10-31

**Toolchain `6.7.9` → `6.7.18`; vyakarana `2.4.0` → `2.10.0`, darshana
`1.3.0` → `1.7.0`, cyim-lsp `1.5.3` → `1.5.4`; `cyrius.cyml` cut back to a
manifest.**

- No dependency changed an API cyim calls.
- The new toolchain's lint found 25 literal writes whose length was off by one.
  CI's lint gate would have failed on them at the new pin, so they are fixed here.
- Highlighting picks up vyakarana's grammar fixes through 2.10.0 and three new
  languages: Lean, MDX and NASM.

[Release audit](docs/audit/2026-10-31-1.11.1-audit.md).

### Fixed — write lengths the 6.7.18 lint caught

cyrlint's write-length rule (cyrius 6.7.11, widened at 6.7.12) flags
`syscall(1, fd, "<literal>", N)` when `N` is not the literal's byte length.

- **24 usage and error messages in `src/cli.cyr` wrote a NUL to stderr.** They
  cover `--grepfiles`, `--grep`, the replace verbs, `--write` and `--batch`.
  Each passed one byte too many, so it wrote the literal's terminator after its
  newline. On 1.11.0, `cyim --grepfiles pat` ends its stderr with `\n\0`; it now
  ends with `\n`. Exit codes and stdout are unchanged.
- **`tests/perf.bcyr` lost a newline.** One bench header was one byte short: its
  `×` is 2 bytes in UTF-8. So it dropped its newline, and the result printed on
  the header's line.

Each corrected length was checked against an independent decode of its literal.

### Added — Lean, MDX and NASM highlighting

vyakarana 2.9.9 added three grammars. cyim now loads and routes them:

- **Routing** (`src/lang.cyr`): `LANG_COUNT` 46 → 49, appended under the
  append-only index rule. `lean` (46) gets `.lean`, `mdx` (47) gets `.mdx`, and
  `nasm` (48) gets `.nasm`.
- **Loading** (`src/highlight.cyr`): `HL_GRAMMAR_COUNT` 46 → 49.
- **`.asm` is unchanged.** vyakarana's `nasm` grammar also claims `.asm`, but
  cyim's routing wins and `.asm` stays on `asm_x86_64` as before.

### Changed — toolchain and dependencies

- **cyrius `6.7.9` → `6.7.18`.** Every target builds with no warning: x86_64,
  `CYRIUS_DCE=1`, `--agnos` and `--aarch64`.
  - **Unchanged for cyim:** no stdlib module was renamed, split or folded, no
    stdlib function cyim calls changed, and `[deps].stdlib` stays as it was.
  - **`cyrius audit`'s fmt stage now takes `cyrfmt --check`'s verdict**
    (6.7.12). That closes the disagreement between the two that 1.11.0 recorded.
  - **Security:** 6.7.18 fixes 13 audited issues, none in a module cyim
    compiles. The audit lists them.
- **vyakarana `2.4.0` → `2.10.0`, and `grammars/` re-synced from the tag.** 45
  grammar files changed and 3 were added. No public function cyim calls changed
  signature or meaning. What changes on screen:
  - number literals are single tokens: floats, `1_000`, type suffixes;
  - Cyrius `#ifdef` / `#define` lines highlight as preprocessor;
  - Rust, JS and TS block comments, shell heredocs and string prefixes are
    recognized.

  Chunked tokenization now matches whole-buffer tokenization, and is linear. That
  is latent here, because cyim tokenizes whole buffers. The bundle's stdlib
  sidecar shrinks to `alloc`, `string`, `vec` and `io`, all already declared.
- **The re-sync is not optional.** The editor loads grammars from disk by
  absolute path, never from the bundle's embedded copies. Stale files would run
  the 2.10.0 parser over 2.4.0 grammars, and no test would notice. The `Tests`
  section below closes that gap. `src/highlight.cyr`'s table comment now says so.
- **darshana `1.3.0` → `1.7.0`.** The API has been frozen since 1.0.0, and these
  releases only add to it:
  - `tty_sgr_len` and `tty_sgr_strip_buf` (1.4.0);
  - per-fd AGNOS arms for `tty_isatty`, `tty_echo_off` and `tty_flush_input`
    (1.5.0; an `--agnos` build of them needs cyrius ≥ 6.7.11);
  - `tty_isatty_is_per_fd` (1.6.0);
  - `tty_winsize_px` (1.7.0).

  cyim calls none of them. Why not is in roadmap.md § Dependency notes.
- **cyim-lsp `1.5.3` → `1.5.4`.** A toolchain-pin release, with no code change.
- **`lib/` and `cyrius.lock` were regenerated from scratch** with
  `rm -rf lib/ cyrius.lock && cyrius deps`. There are still 46 files, 30 of them
  changed. The lock drops the stale `darshana 1.0.0` commit row that 1.11.0 left
  behind; cyrius 6.7.12+ flagged it on every resolve. `cyrius deps --locked`
  passes.

### Changed — `cyrius.cyml` is a manifest again

The manifest goes from 199 lines to 57. Since 1.7.0 it had accumulated a
narrative for every dependency bump, which is history this file already holds. It
now carries declarations only, plus a one-line purpose comment per dependency. The
one durable item, darshana's deliberately unadopted functions and the reason for
each, moved to roadmap.md § Dependency notes. `cyrius deps --locked` confirms that
the cut manifest resolves exactly the same `lib/` and lock.

### Tests

- **`tests/lang.tcyr`: 110 → 119.**
  - The new indices and routes: `.mdx` is not `.md`'s markdown, and `.nasm` is
    not `.asm`'s `asm_x86_64`.
  - Every `grammars/` file must load from disk under the bundled vyakarana. That
    disk path is the editor's, and no test reached it before, because under
    `cyrius test` vyakarana serves its embedded copies. The new check reads
    `./grammars/<name>.cyml`; the `./` misses the embedded key.
  - Mutation-checked: corrupting `grammars/lean.cyml` fails it.
- **`cyrius test`:** 23 suites, 1329 → **1338** assertions, 0 failures, 0
  warnings. The totals are the same under `cyrius test --aarch64`.
- **`cyrius fuzz`:** 5 / 5.
- **Smoke tests:** CLI 128 / 0, LSP 13 / 0, PTY integration 58 PASS, plus the
  DCE parity re-run.
- **Static checks:** `cyrius doc --check` reports 0 undocumented. `cyrfmt
  --check` and `cyrius lint` are clean across `src/`, `src/plugins/`, `tests/`
  and `fuzz/`.
- **`cyrius audit`** still exits 1 on its docs stage, on the same 48 test and
  fuzz helpers as 1.11.0. Its lint stage is clean again.

### Binary

`CYRIUS_DCE=1`, compared with 1.11.0 built the same way at its own pin:

| Target | 1.11.0 (6.7.9) | 1.11.1 (6.7.18) |
|---|---:|---:|
| x86_64 Linux | 1,098,280 B | **1,057,560 B** (−40,720) |
| agnos | 1,074,016 B | **1,033,480 B** (−40,536) |
| aarch64 Linux | 1,487,280 B | **1,483,440 B** (−3,840) |

For x86_64, the pin alone accounts for −4,112 B (1,094,168 B with 1.11.0's
deps). The dependency move accounts for the other −36,608 B, not attributed
further.

### Benchmarks

`tests/perf.bcyr`, three interleaved rounds each of 1.11.0 (from a worktree at
its own pin) and 1.11.1. **Not a re-baseline**: the host was shared, at load
average 12 on 16 cores.

Every workload is within run-to-run noise. The clearest movement:

- `highlight_buf_1MB_cyrius`: 530.0–552.9 ms → 481.4–532.2 ms, about 9 % lower
  at the median (vyakarana 2.10.0).
- `buf_fill_1MB`: 13.9–22.2 ms → 14.3–17.8 ms.
- `render_build_line_80c_x1000`: 556–627 µs → 339–651 µs. The spread is the
  host.

1.11.0's `highlight_buf_cache_hit_x1000` was not captured, because the perf.bcyr
newline fixed above glued it onto its header line. 1.11.1 measures 31.1–32.5 µs.
The last clean baseline is still the 1.8.6 table in BENCHMARKS.md.

## [1.11.0] — 2026-10-12

**Toolchain `6.6.2` → `6.7.9`, darshana `1.0.0` → `1.3.0`, and the four
darshana-survey bugs (BUG-003 … BUG-006) closed.** Moving the pin surfaced an
aarch64 defect that had broken `:e` there; adopting darshana 1.3.0 surfaced a
SIGPIPE crash that killed the editor whenever its language server died, and
an escape-injection gap outside the buffer. All fixed, each with a regression
test that fails against 1.10.1.

### Fixed — BUG-003: Delete typed `~`; long key sequences leaked as keystrokes

`editor_feed` assumed every CSI escape was exactly three bytes
(`ESC [ <final>`) and recognized one only when it arrived whole in one read.
Measured against 1.10.1, in INSERT: Delete (`ESC [ 3 ~`) produced `~abc`;
PgUp / PgDn / Insert / Home / End / F5 / a bracketed-paste marker / an SGR
mouse report typed `~~~~~5~00~0;10;5M`; Ctrl-Right typed `;5C`; the Linux
console's F1 (`ESC [ [ A`) typed `A`. And a sequence an 8-byte read cut in
two — a burst of held-arrow 3-byte sequences does not divide 8 — ran its ESC
as a mode exit and its final byte as a command.

The decoder (`src/driver.cyr`) now runs every CSI to its final byte, however
long, and keeps its state in the editor record, so a sequence split across
reads decodes exactly as if it had arrived whole:

- **Arrows** — any parameters (a modifier) are ignored, so Ctrl-Right moves
  like Right.
- **Delete** (`ESC [ 3 ~`, with or without `;<mod>`) is the new `KEY_DELETE`
  (256 — deliberately not a byte): `x` in NORMAL, a forward delete that stays
  in INSERT (inside the session's undo unit — one `u` undoes the whole
  insert), the selection in VISUAL, swallowed on the command line.
- **Everything else is swallowed whole.** A byte that cannot continue a CSI
  abandons it and is fed normally; an ESC inside a CSI starts over.
- **Split reads.** A read that FILLS its buffer is fed with the new
  `editor_feed_cont`, which carries a trailing ESC rather than taking it as
  the Esc key; the interactive loop waits at most `ESC_SEQ_TIMEOUT_MS` (50 ms)
  for the rest before `editor_feed_flush` resolves it (a held ESC becomes
  Esc; a partial CSI is dropped). A lone ESC that ends a short read — a real
  Esc keypress — still takes effect at once, exactly as before. `--headless`
  flushes at end of input. `editor_feed_pending` reports a held sequence.

**Not decoded, deliberately: SS3** (`ESC O <final>` — F1–F4 on xterm-style
terminals). `O` is "open line above", and `<Esc>O` typed quickly lands in one
read, so decoding it would eat a real command. Filed as BUG-007.

### Fixed — BUG-004: the agnos keyboard decoder (chakshu's AG1 / AG2)

- **AG2** — the `0xE0` extended-key prefix was a per-batch local, but kbscan#42
  batches arbitrarily: a prefix that ended one batch was lost, so a split
  arrow or Delete vanished and a split media key (`E0 10`) typed `q`. It is
  module state now.
- **AG1** — the count kbscan#42 returns was trusted against the 64-byte scan
  buffer; `n = 200` decoded 136 phantom keys from past its end. Clamped.
- **Delete** now emits `ESC [ 3 ~`. It emitted DEL (127) — Backspace's byte —
  so on agnos Delete deleted to the LEFT. Measured on the real agnos kernel
  under QEMU (`i ZED ← ← Delete Esc :wq`): 1.10.1 saved `EDalpha line one`,
  1.11.0 saves `ZDalpha line one`.

The decoder's pure half now compiles under `CYIM_AGNOS_KBD_DECODER` (defined
by the agnos target, and by `tests/agnos_kbd.tcyr` for itself), so it is
unit-tested on every host; only the kbscan read stays agnos-only.

### Fixed — BUG-005: C1 control bytes reached the terminal

`render_ctrl_substitute` caught C0 and DEL (audit F-1) but every byte
>= 0x80 went out verbatim — including the 8-bit C1 controls CSI (0x9B), OSC
(0x9D), DCS (0x90) and ST (0x9C), raw or UTF-8-encoded (`C2 80`–`C2 9F`).
Architecture note 003 explains why it had been left open: 0x80–0x9F are also
UTF-8 continuation bytes, so a byte-at-a-time check would break every
non-ASCII file. The new `render_c1_at` decides it by **decoding** (RFC 3629,
the rule darshana's `tty_sanitize_buf` applies in UTF-8 mode): a C1 control
is shown as **`<xx>`** (vim's display for these code points), well-formed
UTF-8 is untouched byte for byte, and malformed bytes outside 0x80–0x9F keep
their pre-1.11 verbatim form. Caret notation (`^X`) for C0 is unchanged.

### Fixed — BUG-006: an invalid 256-colour index could be emitted

`_render_emit_fg` composed `\e[38;5;Nm` by hand with `_render_u16_ascii`,
which clamped to 999 — enough for the 1.8.3 F-2 byte budget, not for the
domain: 256–999 went out as `\e[38;5;999m`. It now delegates to darshana's
`tty_fg_256_buf`, which validates [0, 255] and writes nothing on a refusal; a
refused index draws its token uncoloured. Bytes for every valid index are
unchanged. `_render_u16_ascii` is deleted (the itoa sprawl is three now).

### Fixed — found during this cut

- **The editor died when its language server did.** A write to the LSP
  server's stdin after the server exits raises SIGPIPE, whose default action
  kills the process. Reproduced against 1.10.1: kill `cyrius-lsp`
  mid-session, type one key — cyim died (signal 13) with unsaved changes and
  the terminal raw on the alternate screen. The editor loop and `--headless`
  now hold a **SIGPIPE guard** — a darshana `TTY_SIGMASK_PIPE` signalfd — so
  the write fails with EPIPE, which the LSP client already treats as "server
  gone". The guard is **drained before it is closed**: closing unblocks the
  mask, which would otherwise deliver a SIGPIPE taken on the last keystroke
  and kill a clean exit with status 141 (mutation-tested). The same guard
  keeps `cyim file | head -c1`-style dead stdout from killing the editor.
- **Escape injection outside the buffer.** The file path (argv, `:e`, LSP
  URIs), status messages, plugin status segments, the command line, and the
  `:lsp-find-refs` picker — whose rows carry a preview of a line from another
  file — were written raw. A file named `$'x\e]0;PWNED\a'` retitled the
  terminal. They now go through darshana's `tty_sanitize_buf` (UTF-8 mode:
  C0, DEL, C1 and malformed UTF-8 each become one `?`). Plugin segments were
  also written one `write(2)` per byte, every frame; now one per 256 bytes.
- **`:e` was broken on aarch64.** `_cmd_file_size` issued `syscall(8, …)` —
  lseek on x86_64 only; aarch64's 8 is `getxattr`, which answered -EFAULT, so
  every `:e <existing file>` (and every LSP cross-file jump) failed as "file
  not found". `cyrius test --aarch64` failed 16 `command.tcyr` assertions and
  `plugin.tcyr` crashed. The aarch64 build had warned about the line since at
  least 6.6.2. Now `xlseek` (each target's own lseek). On agnos 8 is `dup`
  (per the stdlib's agnos table — a stub returning the fd), so the size cap
  could not have applied there; not measured on agnos.
- Two more literal syscall numbers made target-correct: the grammar-dir
  `readlink` (89 — `gpu_caps` on agnos, with the path literal as its output
  buffer) is now `sys_readlink` per target, and `--probe`'s nanosleep (35 —
  `unlinkat` on aarch64, rescued only by the backend's rewrite) is
  `sys_nanosleep`.

### Changed — teardown order (darshana 1.1.4)

The exit path closed the resize watch first and restored termios last — the
order darshana 1.1.4 retired. Now `tty_cooked()` → `tty_alt_leave()` →
`tty_sgr_reset()` → signalfds last (resize watch, then the drained SIGPIPE
guard). Against 1.10.1 with stdout a pipe whose reader had gone, cyim died on
its first write and left the terminal raw; it now exits 0 with the terminal
cooked.

### Changed — toolchain and dependencies

- **cyrius `6.6.2` → `6.7.9`.** Every target builds with no warning; the one
  the move surfaced (aarch64 raw `lseek`) is fixed above. No 6.7 language
  feature is adopted. 6.7.9's lint flagged two comments whose roadmap
  cross-reference wrapped onto the previous line — re-wrapped.
- **darshana `1.0.0` → `1.3.0`** (1.3.0 needs cyrius ≥ 6.7.2). Adopted:
  the amended teardown order, `TTY_SIGMASK_PIPE`, `tty_read_signal` (the
  resize drain cyim read by hand), `tty_sanitize_buf`, `tty_fg_256_buf`, and
  `tty_sgr_buf` / `tty_sgr_reset_buf` / `tty_sgr` / `tty_sgr_reset` in place
  of hand-built SGR bytes (identical bytes). Not adopted, with reasons in
  `cyrius.cyml`: `tty_winsize_or`, `tty_raw_nonblock`, `tty_paste_enable`
  (bracketed paste needs designed paste semantics — roadmap), and the frame
  composers.
- vyakarana `2.4.0` and cyim-lsp `1.5.3` unchanged — both build clean at 6.7.9.
- **`lib/` is regenerated, not mirrored.** `rm -rf lib/ && cyrius deps`:
  112 vendored files → 46 (the declared closure), `cyrius.lock` 112 → 46
  rows. The old full mirror had gone stale silently — the 1.10.1 build
  warned that twelve folded libs in it were older than the 6.6.2 snapshot
  (niyama 1.0.7 against 1.0.10, …) and compiled the stale copies.
  `lib/niyama.cyr` is no longer vendored; it is read from the pinned snapshot.
- Four test suites and the bench harness lacked includes their callees need
  (`marks.cyr`, `command.cyr`'s chain) and printed 40 "undefined function"
  warnings between them on every run; now zero.

### Behaviour changes, deliberate

- Delete deletes (all modes, both targets); on agnos it no longer acts as
  Backspace. Modified arrows move; other multi-byte keys do nothing.
- A C1 control in a file shows as `<xx>` (4 columns) instead of reaching the
  terminal. Controls in paths, messages, segments, picker rows and the
  command line show as `?`.
- `--headless`: escape sequences decode the same wherever stdin's reads cut
  them; an unfinished CSI at end of input is dropped (1.10.1 dispatched its
  bytes as keys). A trailing lone ESC is still the Esc key.
- A read ending in ESC that filled the 8-byte buffer waits up to 50 ms for
  the rest of a possible sequence before Esc takes effect.

### Known residual — the LSP server inherits two blocked signals

The SIGWINCH watch (since 1.10.0) and the SIGPIPE guard block their signals,
and a block survives `fork` + `execve`. The LSP server is spawned lazily,
mid-session, by the cyim-lsp bundle's own `fork` / `execve` with no hook
between them, so it starts with SIGWINCH and SIGPIPE blocked. cyim cannot
unblock in the child, and closing the guard around the spawn would re-expose
the editor during the handshake write that races a server dying at start-up.
The fix belongs in the bundle (reset the child's mask before `execve`, as the
cyrius 6.7.9 stdlib exec family now does) — recorded in roadmap.md
§ Dependency notes.

### Tests

- `cyrius test`: **23 suites, 1329 assertions, 0 failures, 0 warnings**
  (1.10.1: 21 / 1226). New: `tests/feed.tcyr` (52 — every group from "Delete
  in INSERT" on fails against the 1.10.1 decoder; 25 failures measured),
  `tests/agnos_kbd.tcyr` (23 — mutation-tested for AG1, AG2). `render.tcyr`
  60 → 84 (BUG-005; with the C1 check disabled, 20 fail and the
  well-formed-UTF-8 group still passes). `cyimrc.tcyr` 66 → 70 (BUG-006: the
  `_render_u16_ascii` group became exact-byte and refusal checks on
  `_render_emit_fg`, plus a pipeline check that a forced out-of-range palette
  emits no index > 255).
- `cyrius test --aarch64` (qemu): the same 1329 / 0.
- `cyrius fuzz`: **5 / 5** — new `fuzz/feed.fcyr`, 300 random 64-byte streams
  dense in escape bytes: feeding a stream in random 1–9-byte chunks must
  leave the editor exactly where feeding it whole does. The 1.10.1 decoder
  fails it.
- `tests/integration_smoke.py`: **+9** checks (49 → 58 PASS lines), every one
  but the ESC-timeout pair failing against the 1.10.1 binary: file-name
  escape, C1 in content, Delete in INSERT, ESC timeout, the language server
  dying mid-session (`:wq` must still exit 0 — proves the drain), stdout to a
  dead pipe (exit 0, terminal cooked), and two `--headless` inputs that
  differ only in where the 8-byte reads cut a sequence. Its child resets
  SIGPIPE to SIG_DFL: Python starts with it ignored, which is how a SIGPIPE
  death hides from `drive()`.
- `cyrius smoke` 13 / 13; `tests/cli_smoke.sh` 128; DCE parity re-runs the
  integration smoke green; agnos full-screen QEMU test PASS.

### Benchmarks

`cyrius bench tests/perf.bcyr` runs clean, but the host was shared (load
average 8–18 on 16 cores), so **BENCHMARKS.md is not re-baselined** and no
speed claim is made. Measured as interleaved runs of 1.10.1 and 1.11.0 in the
same window: `render_build_line_80c_x1000` 275–309 µs → 307–377 µs; a 1.11.0
build with the BUG-005 decode check removed measured 298–328 µs, so of the
≈ 10 % about 3 % is that check and the rest the toolchain move.
`buf_fill_10MB` and `buf_move_10K_cycles_10MB` were inside run-to-run spread.

### Binary

`CYRIUS_DCE=1`, against 1.10.1 built the same way at its own pin:

| Target | 1.10.1 (6.6.2) | 1.11.0 (6.7.9) |
|---|---:|---:|
| x86_64 Linux | 1,062,544 B | **1,098,280 B** (+35,736) |
| agnos | 1,038,064 B | **1,074,016 B** (+35,952) |
| aarch64 Linux | 1,615,440 B | **1,487,280 B** (−128,160) |

Not attributed further: a toolchain minor, a regenerated `lib/`, darshana
1.3.0 and this cut's code all moved at once.

## [1.10.1] - 2026-09-11

### Changed

- **Toolchain `6.5.35` → `6.6.2`.** No source change; the value form needed none.
  Build, tests, and any bench/fuzz/distlib target the repo ships re-verified at the new pin.


## [1.10.0] — 2026-08-23

**cyim uses your whole terminal, and repaints when you resize it.**

Until now every target except agnos drew a **fixed 24×80** no matter how big
the terminal actually was — on a modern wide terminal, a quarter of it.
darshana has shipped `tty_winsize` since 0.4.0; cyim simply never called it.

### Added — real terminal geometry

`_query_winsize` (`src/tty.cyr`) asks the terminal at start-up **and on every
frame**, so a resize is reflected at the next keystroke even where the live
path below is unavailable. One ioctl per frame, against a full-buffer
retokenize — not a measurable cost.

Falls back to 24×80 when the terminal will not answer (not a TTY, ioctl
fails), and **reports which it gave**, so a caller can tell "the terminal says
24×80" from "the terminal said nothing".

**Clamped, and the clamp is the point.** `ws_row` / `ws_col` are u16, so a
terminal may claim 65535 of either — and the value becomes render loop bounds
and buffer budgets. The **1.8.3 audit (F-3) fixed those buffers to be bounded
by their own size rather than by `cols` specifically because this feature
would make terminal geometry live input**; clamping at the source is the other
half, so the absurd value never enters the system rather than being caught at
each sink. Floor matters too: a 0- or 1-row grid makes `render_frame`'s
`rows - 1` status arithmetic degenerate.

### Added — live repaint on SIGWINCH

Redrawing *when* the terminal resizes, rather than at the next keystroke,
needs the blocking `read(stdin)` woken by something other than a keypress.
Three mechanisms were considered:

- **A signal handler** — refused upstream. darshana's ADR 0002 declines to
  ship a `sigaction`-shaped install API because of the `sa_restorer`
  trampoline trap, and cyim is not going to hand-roll one.
- **A read timeout** (termios `VMIN=0`/`VTIME=N`) — would make an idle editor
  wake several times a second forever, and means reaching into the termios
  state darshana owns, explicitly outside its state-restore model.
- **signalfd + epoll** — SIGWINCH becomes a readable fd and the loop waits on
  `{stdin, that fd}`. No handler, no polling, no termios meddling. **Chosen.**

`tty_open_signalfd(TTY_SIGMASK_WINCH)` blocks the signal and returns the fd;
`tty_close_signalfd` unblocks it on the way out. The `epoll_event` layout
follows the stdlib reactor's own ABI split — data at offset 4 on x86_64
(packed), offset 8 on aarch64 (aligned).

**Entirely optional.** Every failure — no signalfd, no epoll, a failed
register — falls back to the plain blocking read, and the per-frame query
still keeps the grid correct. A resize watch that could not be established
must not stop the editor from starting. macOS (kqueue, no epoll) and agnos get
matched stub definitions rather than an `#ifdef` around the call site.

⚠ **One subtlety worth naming**: waking for a resize and reaching EOF both
leave the read count at 0. Conflating them would make **every terminal resize
quit the editor**. A `have_keys` flag separates them.

### Changed

- `src/main.cyr`'s geometry moved to **`src/tty.cyr`**, which is where TTY
  concerns belong and — not incidentally — the only way a `.tcyr` can reach
  them, since `main.cyr` runs its entry point at include time. It sits
  **outside** the per-target gates: darshana ships `tty_winsize` for Linux and
  agnos both, and putting it inside the Linux arm broke the agnos build once
  during this cut.
- `--headless` deliberately opens no resize watch — there is no TTY to resize.

### Tests

- `tests/render.tcyr` **+9**: `_query_winsize` always yields a drawable grid
  inside `[MIN, MAX]`; the no-TTY fallback is exactly the documented default
  **and is reported as a fallback** (mutation: making it claim success fails
  that assertion); and render honours `out_max` at the clamp ceiling.
- `tests/integration_smoke.py` **+4**, driven through a real pty because
  `_query_winsize` reads fd 0 and the unit suite has no terminal:
  - a taller terminal draws more lines (10 → 48)
  - a wider terminal draws wider lines (36 → 95)
  - **65535×65535 is clamped and renders** rather than crashing or hanging
  - **repaints on SIGWINCH with no keystroke** (22 → 48 lines)

### Verification

- `cyrius tests` — 21 suites, **1226 assertions**, 0 failures · `cyrius fuzz`
  4/4 · `cyrius smoke` 13/13 · `tests/cli_smoke.sh` 128 · PTY integration
  smoke all PASS, including the four new geometry cases.
- `cyrius lint` 0 warnings / 0 untracked deferrals · `cyrfmt --check` clean ·
  0 undocumented public fns · all three targets build.

### Binary

**1,201,776 B** (+32 B vs 1.9.3).

## [1.9.3] — 2026-08-23

**Closeout cut for the 1.9.x cycle — all 11 `CLAUDE.md` steps, run at P(-1)
depth.** Full audit:
[`docs/audit/2026-08-23-1.9x-closeout.md`](docs/audit/2026-08-23-1.9x-closeout.md).

**2 findings, both fixed. No regressions.** And a first: **no known-red gate.**
Every prior closeout ran with `cyrius smoke` at 4/9.

### Fixed — the config read cap fabricated a value

`cyimrc_load_path` reads at most 8 KB, then parsed the trailing unterminated
bytes as a complete line. When the cut lands **mid-value** the partial number
is applied — and because it is *shorter*, it can land back inside the valid
range and pass every validation layer added at 1.8.3.

Measured, with the fixture padded so the 8192-byte boundary falls inside the
digits:

```
file says:     palette.keyword = 199999    out of range — correctly rejected when whole
cyim applied:  palette.keyword = 19        in range — silently painted
```

A colour from a line that says something else, with no error anywhere. **1.9.2
made it more reachable**, not less: cyim now reads two config files, each with
its own cap.

The trailing partial line is now parsed **only when the file fitted**. An
over-cap config loses its last line rather than misreading it. `CYIMRC_READ_CAP`
is named, and `cyimrc_truncated()` reports the condition instead of leaving it
silent.

Mutation-tested **in both directions**, because the over-correction is as wrong
as the bug: parsing the partial line always reproduces the fabricated `19`;
dropping it always breaks a legitimate unterminated final line. One assertion
fails on each.

### Fixed — two accessors with no caller anywhere

`cyimrc_home_applied()` / `cyimrc_local_applied()` were added at 1.9.2 so the
config precedence would be *observable*, and then nothing asserted on them. The
dead-code sweep flagged them as the only two symbols in the tree with no
caller.

Per [architecture note 004](docs/architecture/004-reading-the-dce-report.md)
that makes them a coverage hole rather than dead code — **the same shape as
`diag_msg` at 1.8.5**, and the second time that note's check has earned its
keep. The fix is the test, not deletion.

Asserted as an **invariant** rather than against specific paths: the harness
runs against whatever `$HOME` and cwd it has, so "did it find a home config" is
not knowable, but "the return value agrees with the flags" is — and that is the
contract. Plus a hermetic check that the flags reset per load rather than
accumulating, which is the part that would rot silently.

### Considered and declined — the itoa sprawl

**Four decimal-to-ASCII implementations** now live in `src/`:
`_buf_append_dec`, `_cmd_ls_put_int`, `_render_u16_ascii`, agnos's
`_al_put_uint`. Same five-line reverse-fill loop, four times — well past
"wait for the third instance" on count.

**Not merged, deliberately.** Their sinks differ in exactly the way that
matters: one writes raw, one goes through a bounds-checked putter, one carries
a **domain clamp that is load-bearing** (audit F-2), and one is `#ifdef`-gated
and writes via `syscall`. A shared core would be used four different ways, and
its failure mode — someone improving it and dropping the render clamp — is
worse than the duplication it removes. The duplicated part is the loop; the
parts that carry safety are precisely the parts that differ.

Recorded in the roadmap watch list with the count and the reasoning, so the
next closeout has the data rather than re-deriving it. **Trigger: a fifth
instance, or a bound bug in any of the four.**

### Verification

All 11 closeout steps pass, plus the P(-1) additions:

- **Tests + fuzz** — 21 suites / **1216 assertions**, fuzz 4/4, **`cyrius
  smoke` 13/13**, CLI smoke 128, PTY integration smoke, DCE parity. Clean build
  from `rm -rf build`; `--agnos` and `--aarch64` cross-builds pass.
- **Security re-scan** — no `sys_system`, no `/bin/sh`, no raw `execve`/`fork`;
  all four M6/M7 guards present; no stack buffer ≥ 64 KB; **0 slot-vs-byte
  findings**; **0 unused globals**. The new env-var → path → open chain has no
  fixed-size buffer anywhere on it.
- **External research** — vim's rc-file CVE corpus reviewed against 1.9.x's new
  surface. Modeline RCE is refused by architecture; `.exrc`-from-cwd is decided
  at ADR 0005; config-value-to-corruption was closed at 1.8.3 and re-verified.
  One accepted residual named: `sudo cyim` with a preserved `$HOME` reads the
  invoking user's config as root — vim's behaviour, follows from ADR 0001 § 5,
  and the blast radius is a colour.
- **Dead code** — floor 27, **every symbol with a caller** after the fix above.
- **Cleanup** — 0 stale comments, 0 orphans, 0 TODO/FIXME in `src/`, 0 lint
  warnings, 0 untracked deferrals, 0 undocumented fns.
- **Downstream** — `agnoshi` / `aethersafha` still show zero integration
  references. The live consumer is `daimon` via the CLI verbs — **and as of
  1.9.1 the LSP surface too**, the first closeout where that is true.
- **Benchmarks** — unmoved; every delta inside run-to-run spread.

### Binary

**1,201,744 B** (+16 B vs 1.9.2).

### The 1.9.x cycle, closed

| | 1.8.7 | 1.9.3 |
|---|---:|---:|
| Assertions | 1177 | **1216** |
| LSP smoke | **4/9 — red** | **13/13 — gated** |
| Dead-code floor (uncalled) | 24 (0) | 27 (0) |
| Open bugs | 1 | **0** |

Three cuts of substance: `o` / `O` (and the `A` bug they uncovered, shipped
since `A` landed), BUG-002 closed, and ADR 0005 decided *and* implemented.

**Nothing open blocks 1.10.0.** ADR 0005 left a **live obligation** rather than
a deferral: every new `.cyimrc` key must be classified local-overridable or
home-only when it is added.

## [1.9.2] — 2026-08-23

**Your config now lives in your home directory.** ADR 0005 is decided and
implemented: `$XDG_CONFIG_HOME/cyim/cyimrc` is the primary config, and a
project-local `./.cyimrc` overrides it key by key.

Until now cyim read config from **only** the current directory — so a user had
no settings that followed them between projects, and every preference was
whatever the directory they happened to be in said it was.

### Added — a user-level config path

| # | Path | Role |
|---|---|---|
| 1 | `$XDG_CONFIG_HOME/cyim/cyimrc`, else `$HOME/.config/cyim/cyimrc` | Your config; follows you between projects |
| 2 | `./.cyimrc` | Per-project override |

**Overrides are key by key.** The loader stores into per-setting slots, so a
local file that changes one colour inherits every other setting from your user
config — you never restate a palette to change one entry.

`_cyimrc_join` refuses an empty directory rather than producing a path from
it: with `$HOME` and `$XDG_CONFIG_HOME` both unset the user-level file is
**skipped, not guessed at**. cyim will not read `/.config/cyim/cyimrc`.

`cyimrc_home_applied()` / `cyimrc_local_applied()` report which files actually
took effect, so the precedence is observable rather than inferred — "why is my
colour different in this repo" should have an answer someone can check.

**Fully backward compatible.** Every existing `./.cyimrc` keeps working
identically: cwd is still read and still wins.

### Decided — [ADR 0005](docs/adr/0005-cyimrc-cwd-trust-boundary.md) is Accepted

The open question was whether a config file found in the *working directory*
should be loaded at all. `./.cyimrc` is the **directory's** input, not the
user's — clone a repo, `cd` in, open a file, and you have applied that repo's
configuration without reading it. That is vim's `.exrc` problem, which vim
answers with `exrc` + `secure`, off by default.

**Decision: option C's search path with the gate open.** Local override is
accepted, no flag and no prompt, because the trade is sized by what `.cyimrc`
can currently express — ten colour indexes and three display integers. The
worst a hostile directory achieves is **a wrong colour**, and there is no path
from a config file to code execution, file access or command dispatch, because
cyim has no scripting language for one to reach for. Making people opt in per
project would be friction for no proportional gain.

**What keeps that honest is a rule, not machinery:**

> Every new `.cyimrc` key must be classified as local-overridable or
> home-only when it is added, and the classification recorded in ADR 0005.

Today every key is local-overridable and the table says so. Option D's
restriction becomes *code* the first time a key needs it — building the
mechanism before the thing it restricts is how you get machinery nobody
remembers the reason for. **Keymaps are the first serious candidate**: a
colour from a cloned directory is a wrong colour; a keymap from it decides
what your keystrokes do.

Recorded residuals: no `secure`-style ownership check (cyim has no dangerous
subset to refuse, so it would guard nothing), and symlinked or shared home
directories are trusted per ADR 0001, unchanged.

### Changed — documentation

`docs/guides/cyimrc.md`'s "File location" section said cyim looks in the cwd
and that XDG paths were "deferred to a future bite". Replaced with the real
search order, a worked override example, and a plain statement that **the
local file is the directory's input, not yours** — which the guide never said,
and which is the one thing a user should know about it.

### Tests

`tests/cyimrc.tcyr` **50 → 59 assertions**:

- `_cyimrc_join` builds paths, tolerates a trailing slash without emitting
  `//`, and returns 0 for a null or empty directory — the last being what
  stops an unset `$HOME` resolving to `/.config/cyim/cyimrc`.
- **Local overrides home key by key**: home sets three colours, local
  overrides one, and the other two survive.
- **Precedence is ordered, not incidental** — a control that loads the two
  files in the *reverse* order and asserts home wins. Without it, every
  assertion above would still pass on an implementation that had the
  precedence backwards.

Verified end to end under a pty with a real `$XDG_CONFIG_HOME`: home colours
apply, a local file overrides only the key it names, the untouched home key is
inherited, and bundled defaults apply when neither file exists.

### Verification

- `cyrius tests` — 21 suites, **1209 assertions**, 0 failures · `cyrius fuzz`
  4/4 · `cyrius smoke` 13/13 · `tests/cli_smoke.sh` 128 · PTY integration
  smoke all PASS.
- `cyrius lint` 0 warnings / 0 untracked deferrals · `cyrfmt --check` clean ·
  0 undocumented public fns · `cyrius audit` clean · all three targets build.

### Binary

**1,201,728 B** (+64 B vs 1.9.1).

## [1.9.1] — 2026-08-23

**LSP works. BUG-002 is closed** — the feature has been dead on its only
supported platform since the fold-in at 1.4.0, and this cut is a **one-line
tag bump**.

`cyrius smoke`: **4 passed / 9 failed → 13 passed / 0 failed.**

### Changed

- **`[deps.cyim-lsp]` `1.5.2` → `1.5.3`.** **No cyim source change.** The
  defect was never cyim's: `_lsp_proc_exec` in the vendored bundle declared
  `var argv[4]` — four *bytes* for four 64-bit pointers. So
  `lsp_client_start_default()`'s `("/usr/bin/env", "cyrius-lsp", 0)` wrote 24
  bytes into 4, `execve` received a clobbered vector, and the child died on
  its own `sys_exit(127)`.

  The symptom was **silence**: `lsp_client_start_default()` returned -1,
  `lsp_client_describe()` said `"(not attached)"`, and stderr was empty —
  because `execve` never took, so `env` was never there to complain it could
  not find `cyrius-lsp`. Root-caused from this repo at 1.8.2 by narrowing
  spawn-vs-handshake with a four-step diagnostic; fixed upstream at cyim-lsp
  1.5.3.

  Everything the LSP surface has shipped since 1.4.0 — `gd` goto-def
  same-file and cross-file, `gr` references quickfix, open-in-split,
  diagnostics, the `:lsp-*` ex-commands — was correct code that never got to
  run. It runs now.

### Added — `cyrius smoke` is a CI gate

The structural half of BUG-002, landed in the same cut as its fix.

`tests/smcyr/lsp_fold.smcyr` drives the bundle end to end against a real
`cyrius-lsp`: spawn, `initialize`, describe, idempotent re-attach, stop.
Everything else in CI proves the bundle *compiles* and that the glue registers
its hooks — **none of it proved the wire was connected**, which is exactly how
a dead feature sat unobserved across seven cuts while `state.md` went on
recording "13 PASS".

Deliberately **not** added when CI was repaired at 1.8.2: the harness was red
then, and a gate that fails on day one gets ignored or reverted. It goes in
here because it now passes 13/13.

The runner requirement turned out to be a non-problem — `cyrius-lsp` is in the
toolchain's `[release].bins`, so `install.sh` has been putting it on PATH
since the install step. The step asserts that explicitly, so a packaging
regression fails loudly rather than silently skipping.

### Closed

**BUG-002 (P2)** — open since 2026-08-11. With BUG-001 closed at v1.3.3,
[`roadmap.md` § Open Bugs](docs/development/roadmap.md) is now empty.

That is a statement about what is *tracked*, not a claim that cyim is
bug-free: the 1.8.x line found seven defects nobody had filed, and 1.9.0 found
an eighth in `A`. It means every known defect has been fixed rather than
parked.

### Verification

- **`cyrius smoke` — 13 passed / 0 failed** (was 4 / 9 since 2026-08-11).
- `cyrius tests` — 21 suites, **1200 assertions**, 0 failures · `cyrius fuzz`
  4/4 · `tests/cli_smoke.sh` 128 · PTY integration smoke all PASS · DCE parity.
- `cyrius lint` 0 warnings / 0 untracked deferrals · `cyrfmt --check` clean ·
  0 undocumented public fns · `cyrius audit` clean.
- All three targets build.

### Binary

**1,201,664 B** — unchanged from 1.9.0. The fix is inside the vendored bundle
and DCE-identical at cyim's link boundary.

## [1.9.0] — 2026-08-23

**`o` and `O` — open a line below / above and enter INSERT.** The first
feature cut of the 1.9.x line, and the item the roadmap had marked *"Ready to
implement"* since the agnos bring-up at 1.8.0 surfaced it: `i` worked, `o` and
`O` had no handler at all.

Implementing them uncovered a bug in `A` that has shipped since `A` landed.

### Added

- **`o` — open a fresh line below the cursor's line and enter INSERT on it.**
- **`O` — open a fresh line above the cursor's line and enter INSERT on it.**

  Both are **undoable as one unit** (a single `u` after `oabc<Esc>` removes the
  line *and* its text) and **dot-repeatable** (`.` opens *another* line with
  the same text). Neither needed special-casing to get there: `_dot_begin` and
  `undo_record_pre_op` already key off "an action that enters INSERT", so
  adding `o`/`O` to those two lists is the whole integration. `_dot_replay`
  re-fires the entry key, which is exactly vim's semantics.

  New action ids `ACT_OPEN_BELOW` (16) and `ACT_OPEN_ABOVE` (17) — additive
  under [ADR 0004](docs/adr/0004-plugin-abi-freeze.md)'s freeze envelope; no
  existing id changed shape.

### Fixed — `A` appended BEFORE the character on a one-character line

`insert_to_line_end` used `buf_line_end(b, pos) == line_start` as its "is this
line empty" test. **That test cannot tell an empty line from a one-character
line** — `buf_line_end` returns the index of the last printable byte, which on
a one-character line *is* the line start. So `A` computed an insert position of
`0` and typing produced `Xa\n` instead of `aX\n`.

```
  before          after
  a\n  --A X-->   Xa\n        a\n  --A X-->   aX\n
  ab\n --A X-->   abX\n       ab\n --A X-->   abX\n
```

Two-character lines always worked, which is why every existing test missed it —
and why it survived from the day `A` shipped through three audits.

**How it surfaced is the part worth recording.** `o` copied the same idiom, its
unit tests passed, and then an end-to-end run through the real binary under a
pty disagreed with them: `o` on `a\n` produced `\nXa\n`. The unit suite and the
editor were exercising the same code and only one of them was asking about a
one-character line. Neither the code review at 1.8.7 nor the fuzz harnesses
would have caught it; a fixture that happened to be one byte shorter did.

Both call sites now share `_insert_eol_pos`, which asks the buffer instead of
inferring: a line is empty iff its start is past the buffer or holds the
terminator. `src/render.cyr` has always tested it that way — the two modules
disagreed, and render was right.

### Tests

`tests/insert.tcyr` **37 → 62 assertions**, mutation-tested in three
directions:

- **`A` across every line length** — 2-char, 1-char, empty, and 1-char
  unterminated. Restoring the old `le == ls` test fails 3 of them.
- **`o` / `O` edges** — last line with no trailing newline, an empty line, an
  empty buffer, the first line (where `O` must land on position 0), and an
  empty line in the middle (where `o` must open *below* it, not inside it).
  Dropping `O`'s step-back fails 4; making `o` split mid-line fails 7.
- **Undo and dot** — one `u` removes an `o` plus its text; `.` after
  `oHI<Esc>` opens a second line holding `HI`; `O` repeats too.

Plus a 10-case end-to-end matrix driven through the real binary under a pty —
which is what caught the `A` bug in the first place, and is now the reason the
unit suite covers one-character lines at all.

### Verification

- `cyrius tests` — 21 suites, **1200 assertions** PASS (was 1177), 0 failures.
- `cyrius fuzz` 4/4 · `tests/cli_smoke.sh` 128 · PTY integration smoke all
  PASS · `cyrius lint` 0 warnings / 0 untracked deferrals · `cyrfmt --check`
  clean · 0 undocumented public fns.
- `cyrius smoke` — 4 passed / 9 failed, unchanged: BUG-002, owned upstream.

### Binary

**1,201,664 B** (+4,112 B vs 1.8.7). `build/cyim_agnos` 1,209,880 B ·
`build/cyim_aarch64` 1,615,296 B.

## [1.8.7] — 2026-08-23

**Closeout cut for the 1.8.x cycle — all 11 `CLAUDE.md` steps.** Full audit:
[`docs/audit/2026-08-23-1.8x-closeout.md`](docs/audit/2026-08-23-1.8x-closeout.md).

**2 findings, both fixed. One refactor landed, output byte-identical. No
regressions. 1.8.x is closed; 1.9.0 opens clean.**

### Fixed — code review pass (step 5)

- **`sys_fchmod`'s return was discarded in the atomic save path.** It carries
  the target's permission bits onto the temp before the rename, and a failure
  meant **the rename proceeded at 0644** — a mode-600 file coming back
  world-readable, with no error anywhere. Barely reachable (we own an fd we
  just created), but a silent permission change is not a failure mode to leave
  resting on a guess.

  The fix decides rather than merely checking: "cannot preserve the mode" is
  exactly what [ADR 0006](docs/adr/0006-atomic-save.md)'s in-place conditions
  exist for, and the failure happens **before any write** — so it now **falls
  back to writing in place** instead of failing the save. The `fchmod` moved
  into `buf_save_file` beside the temp-create, so both pre-write fallback
  triggers sit in the one function that owns the fallback decision. The
  invariant that *only* pre-write failures may fall back is now visible in one
  place instead of split across two functions.

  Dropped a duplicate `stat` on the way — `_buf_save_can_rename` already had
  the mode and now reports it through a slot, so a save costs one `stat`.

- **The grammar-path buffer's bound spanned three functions.**
  `_hl_load_one` wrote into a shared `alloc(1024)` scratch with no check. Safe
  by construction — readlink capped at 511, plus 9 for `grammars/`, 11 for the
  longest grammar name, 6 for `.cyml` and the NUL = 537 — but that arithmetic
  was distributed across three functions with nowhere stating it, and the
  input is external (this process's own path length). Named `HL_PATH_BUF` with
  the arithmetic written down; `_hl_load_one` refuses rather than overruns.
  *"Provably fine three call frames away"* is how the 1.8.3 audit's F-3 got
  written in the first place.

### Changed — refactor pass (step 4)

- **`render_build_line` and `render_build_line_naked` were 94.4% identical** —
  73 and 69 code lines differing only in the tail reservation (`out_max - 6`
  vs `- 4`) and the two CRLF bytes.

  That duplication was load-bearing in the worst way: **the 1.8.3 audit had to
  apply the same two bounds fixes to both copies**, and a future fix landing in
  one and not the other would stay invisible until something overran. Two
  implementations of the same bounds arithmetic is one more than can be kept
  correct.

  `render_build_line` is now a wrapper that hands `_naked` a budget two bytes
  smaller and appends the CRLF itself; the reservation works out identically.
  **Verified byte-identical across 46 cases** — 3 lines × 2 widths × plain and
  highlighted × 5 buffer capacities from 20 to 8192, plus an empty buffer,
  comparing exact output bytes before and after. `src/render.cyr` 723 → 663
  lines.

  A latent defect fell out of the rewrite: the old CRLF append was
  **unconditional**, so an `out_max` under 2 wrote past the caller's buffer.
  Not reachable — the two callers pass 1024 and 8192 — and guarded now.

### Verification

All 11 closeout steps pass. Highlights:

- **Tests + fuzz** — 21 suites / **1177 assertions**, `cyrius fuzz` 4/4,
  CLI smoke **128**, PTY integration smoke, DCE parity. Clean build from
  `rm -rf build`, plus `--agnos` and `--aarch64` cross-builds.
- **Dead code** — floor 24, **every one with a caller somewhere**; 0 unused
  globals.
- **Security re-scan** — no `sys_system`, no `/bin/sh`, no raw `execve`/`fork`;
  all four M6/M7 regression guards present; no stack buffer ≥ 64 KB; **0
  slot-vs-byte findings** (the BUG-002 shape) across `src/`, `tests/`, `fuzz/`.
- **Cleanup** — 0 stale comments, 0 orphaned files, 0 TODO/FIXME markers in
  `src/`, 0 untracked lint deferrals, 0 lint warnings, 0 undocumented fns.
- **Downstream** — `agnoshi` and `aethersafha` both present locally and
  **neither has reached the integration point** (zero references in either
  manifest or `src/`), matching state.md's *Planned*. The consumer that *is*
  live is `daimon` via the CLI verbs — which is exactly where the cycle's HIGH
  finding landed hardest, because an agent's only feedback is the exit code.
- **Benchmarks** — nothing regressed. `render_build_line_80c_x1000` is 255 µs
  against 251 µs at 1.8.6, inside spread, and that is the function this cut
  rewrote.
- `cyrius smoke` — 4 passed / 9 failed, unchanged: BUG-002, owned upstream.
  The only known-red gate, and not cyim's to turn green.

### Binary

**1,197,552 B** — **−4,080 B** vs 1.8.6, from the render deduplication.

### The 1.8.x cycle, closed

| | 1.8.0 | 1.8.7 |
|---|---:|---:|
| Assertions | 1129 | **1177** |
| CLI smoke | 118 | **128** |
| Undocumented public fns | 103 | **0** |
| Untracked lint deferrals | 20 | **0** |
| Lint warnings | 10 | **0** |
| Binary | 1,175,856 B | 1,197,552 B |

The cycle's defining discovery: **cyim could destroy most of a file and report
success**, on every write path, reachable by any full filesystem. Found at
1.8.3, made loud there, made harmless at 1.8.4. Everything after it —
1.8.5's cleanliness, 1.8.6's documentation, this closeout — is the
follow-through.

Findings across the cycle: 1 HIGH, 1 MEDIUM, 3 LOW, 3 informational (1.8.3)
plus 2 at closeout. All fixed. Two ADRs written, three architecture notes, and
the ADR/architecture indexes that had been missing since the tree was
scaffolded.

**Nothing open blocks 1.9.0.** Everything deferred is in one table —
[`roadmap.md` § Everything Still Deferred](docs/development/roadmap.md).

## [1.8.6] — 2026-08-23

**Documentation sweep. `cyrius audit`'s "101 undocumented public fns"
advisory is now 0**, and the doc tree — which had drifted up to four minors
behind in three places — is current. No code behaviour change.

### Added — every public function is documented

The advisory had been standing since before the 1.8.x line. The trap in
closing it is that 60 of the 103 are one-line accessors over a record whose
layout is *already* documented, and 103 mechanical `# Get the mode.` lines
would have satisfied the counter while making the files worse.

Each docstring says what the field **means to a caller** — the part you cannot
read off `load64(s + 152)`:

- **`src/mode.cyr` (40)** — the editor-state accessor block. It now reads as a
  self-describing table instead of requiring a scroll up to the layout
  comment, and several lines carry a warning that was previously nowhere:
  `editor_set_mode` is a raw field write that does **not** run the entry/exit
  work a real mode transition implies; `editor_buf` *mirrors* the active
  leaf's buffer in a multi-window session; `editor_last_error` is sticky;
  `editor_yank_register`'s pointer and length must move together or the
  register reads past its own contents.
- **`src/window.cyr` (20)** — the window-record accessors. `window_buf_idx` is
  meaningless on a split; `editor_set_active_leaf` must be given a leaf,
  because render and dispatch both read `window_buf_idx` off it.
- **`src/plugin.cyr` (13)** — the frozen ABI surface, which is the set most
  likely to be read by someone outside this repo. Each registration function
  now states its callback signature, and the ones with a trap say so:
  `post_change` fires per keystroke in INSERT, `status_segment` runs once per
  frame and must not allocate, and a plugin prefix-key registered on
  `(KEY_G, 'g')` silently never fires because built-ins win on conflict
  (ADR 0003 §3).
- **`src/buffer.cyr` (7), `src/buflist.cyr` (7), `src/driver.cyr` (2),
  `src/main.cyr` (4)**, plus eight singles. `main()`'s docstring now carries
  the agent-facing exit-code contract; `bl_path` documents that "no such slot"
  and "slot with no file" are indistinguishable in its return.

### Changed — three documents that had drifted

- **`README.md` was four minors stale.** It said "**1.7.5 — released**",
  listed `cyrius 6.2.36` / `darshana 0.8.0` as the current pins, and told
  readers `cyrius test` runs "~1023 assertions" and `cyrius fuzz` "3
  harnesses". Missing entirely: **1.8.0, the one feature cut of the era** —
  cyim running on AGNOS. Status section rewritten through 1.8.6, pins and
  counts corrected, `sh tests/cli_smoke.sh` added to the build block.
- **`SECURITY.md`'s most recent state was "v1.6.0: 0 CRITICAL / 0 HIGH / 0
  MEDIUM"** — written before the 1.8.3 audit found cyim's **first HIGH**. A
  security policy that reports a clean history when the latest audit found
  silent data loss is worse than one that reports nothing. Now carries the
  1.8.6 state (1 HIGH / 1 MEDIUM / 3 LOW, all fixed), what the HIGH actually
  was, and the two items still open from it — R-1a and ADR 0005, including
  why a cwd-relative `.cyimrc` is a trust question ADR 0001 does not reach.
- **`BENCHMARKS.md` had not been re-run since v1.6.0**, across a span that
  added per-frame bounds checks and reworked the save path twice. Re-run with
  a 1.6.8 → 1.8.6 table, and with two caveats stated rather than implied:
  cyrius 6.5.19 changed the *measurement* (a timer floor is now subtracted),
  and most of the improvement is the toolchain moving 5.10.10 → 6.5.35, not
  cyim. The one attributable line is cold tokenize, where vyakarana 2.4.0
  gives back about half of the +21 % the 2.0.0 streaming migration cost.

### Changed — one table for everything still deferred

The 1.8.x line left open items in **four separate places**: the hardening
audit's residuals, an ADR filed Proposed, an architecture note recording an
accepted limitation, and a refactor whose trigger had fired. No page listed
them together.

[`roadmap.md` § Everything Still Deferred](docs/development/roadmap.md) is now
that page — 8 items, ordered by what they would cost a user rather than by
when they were filed, each with **why it is still open** and **what would move
it**:

| | |
|---|---|
| **BUG-002** | LSP non-functional on Linux; fix is a `cyim-lsp` cut, not cyim's |
| **ADR 0005** | Should `.cyimrc` load from the cwd at all — decide before keymaps widen the surface |
| **R-1a** | xattrs/ACLs not carried across the atomic save |
| **`lang.cyr` refactor** | Two if-chains in lockstep; the end state is a vyakarana metadata query, not a third table |
| **F-7** | Byte-oriented renderer — accepted, not a defect queue |
| **Resize-aware rendering** | darshana has shipped the primitives since 0.4.0; cyim does not call them |
| **F-CO-2** | Waiting for the third instance |
| **`cyrius smoke` in CI** | Lands green with the BUG-002 fix, not before |

Anything deferred from here belongs in that table or it does not exist.

### Verification

- `cyrius audit` — **docs step now silent**; fmt / lint / tests / bench clean.
- `cyrius doc --check` — **0 undocumented across `src/` and `src/plugins/`**
  (was 103 by the per-file count, 101 by audit's).
- `cyrius tests` 21 suites / **1177 assertions** · `cyrius fuzz` 4/4 ·
  `tests/cli_smoke.sh` 128 · PTY integration smoke all PASS · `cyrius lint`
  0 warnings, 0 untracked deferrals · `cyrfmt --check` clean.
- `cyrius smoke` — 4 passed / 9 failed, unchanged: BUG-002, owned upstream.

### Binary

**1,201,632 B** — unchanged from 1.8.5. Comments do not survive compilation;
this cut adds no code.

## [1.8.5] — 2026-08-23

**Dead-code and cleanliness cut, closing audit residual R-2 — and the honest
answer is that there was no dead code to delete.** All 24 cyim-side functions
the DCE report calls unreachable are frozen plugin ABI, test-only
introspection, or documented-deferred config. What the sweep *did* find sat
one level down, in a class the function-level report does not model.

The tree is now lint-clean end to end: **0 warnings and 0 untracked deferrals**
across `src/`, `tests/` and `fuzz/`, down from 20 untracked deferrals.

### Fixed — five named constants the code was not using

Each was declared beside the thing it describes while the code carried on with
the literal. That is worse than merely unused: the declaration and the literal
drift independently, the constant's name shows up in comments as if it were
load-bearing, and someone grepping for it finds nothing but prose.

- **`BUFFER_REC_SIZE = 40`** (`src/buflist.cyr`) sat next to `alloc(40)`. A
  sixth slot in the buffer-registry record would have updated the layout
  comment and left the allocation one slot short.
- **`RENDER_LINE_BUF = 8192`** (`src/render.cyr`) sat next to
  `render_build_line(..., 8192)` — the *bound* is the half that matters, and
  it was the half using the magic number.
- **`KEY_CTRL_R = 18`** (`src/mode.cyr`) — the only seeded binding with no
  printable character, which is exactly why it has a name, and the keymap
  still wrote `map_u64_set(m, 18, ACT_REDO)`.
- **`REPLACE_FIRST_UNIQUE` / `REPLACE_ALL`** (`src/cli.cyr`, `src/main.cyr`)
  were half-wired: the first appeared at one comparison, the second at none,
  and both verb dispatches that *choose* the mode passed a bare `0` / `1`
  while the doc comment above `run_replace` named the constants as if they
  were in use.
- **`_CYIMRC_PALETTE_SLOTS = 80`** was unusable by construction — a
  `var buf[N]` declaration needs a literal — while `_cyimrc_init` and
  `cyimrc_palette` both open-coded the count `10`. Replaced with
  `_CYIMRC_PALETTE_COUNT`, which both bounds now derive from. **This is the
  one genuine deletion in the cut.**

This is the same shape as the bug class the last two audits kept turning up
(`argv[4]`, the `tmp[16]` itoa scratch, the terminal-geometry render bounds):
a size or bound expressed twice, in two places that can disagree.

### Fixed — five stale comments describing states that had stopped being true

- **`src/plugin.cyr`** claimed only 2 of the 6 plugin hooks were wired and
  that the rest "land at v1.3.5+". All six wired **at** 1.3.5 — the comment
  was five minors out of date.
- **`src/mode.cyr`** claimed multi-byte key sequences were "NOT handled here
  yet" and deferred. `Ctrl-W`, `gg` (1.4.2), `m<letter>` and `'<letter>`
  (1.6.0) are all multi-byte and all dispatch **in that file**. Rewritten to
  say what is actually still missing: operator-pending shapes with a count or
  a text object (`d2w`, `di(`).
- **`src/marks.cyr`** deferred `viminfo` persistence and a `:marks` command
  "to 1.6.x" — a window that closed at 1.6.8.
- **`src/mode.cyr`** deferred `cfg_line_numbers` rendering "to M5 perf pass";
  M5 closed long before.
- **`src/test.cyr`** now says why it is empty *and* that it asserts nothing
  while still printing a "passed" line — the trap that made releases through
  1.8.0 report "22 suites / 1150 assertions" when the truth was 21 suites.

### Changed — every deferral is now tracked

`cyrius lint` reported **20 untracked deferrals**. They are now zero, split
three ways rather than blanket-suppressed:

- **8 genuine deferrals** cross-referenced to a new
  [roadmap § Deferred in-source notes](docs/development/roadmap.md) table —
  which is the actually useful outcome: the deferrals are visible in one place
  instead of only to whoever happens to open that file.
- **5 stale notes** corrected rather than referenced (above).
- **7 false positives** given `#skip-lint` with a reason. The rule matches the
  words "follow-up" and "not yet", which in those lines mean *the follow-up
  byte of a prefix sequence* and appear inside assertion messages. The rule is
  wrong about them, and saying so beats inventing a roadmap entry for a noun.

### Added

- **[Architecture note 004 — A DCE report is not a dead-code list](docs/architecture/004-reading-the-dce-report.md).**
  ~514 symbols are unreachable from `main`, 24 of them cyim's own, and
  deleting any would be wrong. The note gives the three structural reasons,
  the question actually worth asking of the report ("does every unreachable
  symbol have a caller *somewhere*?"), the shell loop that answers it, and a
  pointer at where real dead code turned up instead. Written so R-2 does not
  have to be re-derived from scratch at the next closeout.

- **`diag_msg` coverage** (`tests/trailing_ws.tcyr`). It was the only
  cyim-side symbol in the whole tree with no caller anywhere — and it was a
  **coverage hole wearing a dead-code costume**: `diag_line` and
  `diag_severity` were both tested and the third accessor of the same record
  was not. Deleting it would have broken the frozen ABI ([ADR
  0004](docs/adr/0004-plugin-abi-freeze.md)) and left an incomplete accessor
  set. The fix was the test. Every unreachable symbol now has a caller.

### Changed — test hygiene

Ten test lines exceeded the 120-character lint cap (six pre-existing, four
introduced by 1.8.3/1.8.4). All wrapped; `cyrius lint` is now clean over
`tests/` and `fuzz/` as well as `src/`.

**One of those wraps broke a test, and the failure is worth recording.**
Splitting a 100-byte fixture literal as `"...50 chars" + "...50 chars"` looks
like ordinary line-wrapping and is not: **cyrius has no string concatenation**,
so `+` added two pointers and produced garbage, taking four `:e`-file-size-cap
assertions in `tests/command.tcyr` with it. Caught by the suite immediately.
Fixed by shortening the variable name instead, with the reason written down
beside it.

### Verification

- `cyrius tests` — 21 suites, **1177 assertions** PASS (was 1174), 0 failures.
- `cyrius fuzz` 4/4 · `tests/cli_smoke.sh` 128 · PTY integration smoke all
  PASS · PTY DCE parity PASS.
- **`cyrius lint` — 0 warnings, 0 untracked deferrals across `src/`,
  `src/plugins/`, `tests/` and `fuzz/`** (was 20 untracked deferrals and 10
  long-line warnings). `cyrfmt --check` clean. `cyrius audit` clean.
- `cyrius smoke` — 4 passed / 9 failed, unchanged: BUG-002, owned upstream.

### Binary

**1,201,632 B** (+4,096 B vs 1.8.4). The constants-wiring is size-neutral; the
delta is the new comment volume falling out of DCE's alignment rather than any
code change.

### Still deferred

Unchanged and still filed: **ADR 0005** (cwd-relative `.cyimrc` policy,
Proposed), **F-7** (byte-oriented renderer, accepted and documented),
**R-1a** (xattrs/ACLs across the atomic save path), and the `lang.cyr` /
`hl_grammar_name` two-table refactor whose trigger fired at 1.8.2 — that one
wants an ADR and a vyakarana metadata query, not a patch cut.

Also unchanged: `cyrius audit`'s **"101 undocumented public fns"** advisory. It
is a real gap and a real piece of work; it is not dead code, and folding a
documentation sweep into this cut would have buried the findings above.

## [1.8.4] — 2026-08-23

**A failed save no longer destroys the file.** Closes residual **R-1** from
the 1.8.3 hardening audit, per
**[ADR 0006 — Saving is atomic by default, with an enumerated in-place
fallback](docs/adr/0006-atomic-save.md)**.

1.8.3 made a failing save *report* the failure. It did not stop the failure
destroying the data: the target was opened `O_TRUNC`, so by the time a write
failed the original was already gone. Now a save writes a sibling temp and
`rename(2)`s it over the target — atomic within a filesystem, so a reader sees
either the whole old file or the whole new one, and a failure leaves the
original bit-for-bit intact.

The remaining 1.8.3 items — R-2 (dead-code floor), ADR 0005 (cwd-relative
`.cyimrc` policy), and F-7 (byte-oriented renderer) — stay deferred as filed.

### Added

- **Atomic save** (`src/buffer.cyr`). The path: create a sibling
  `<file>.cyimtmp.<pid>.<n>` with `O_EXCL`, `fchmod` it to the target's mode,
  write every byte, `fsync`, `close`, `rename` over the target, then `fsync`
  the parent directory so the rename itself survives a power loss. On **any**
  failure the temp is unlinked and the error returned.

  Measured, 575-byte payload under `RLIMIT_FSIZE` = 100 bytes — the same
  scenario that destroyed 475 bytes at 1.8.2:

  | verb | exit | file on disk |
  |---|---:|---|
  | `cyim --write` | 1 | **intact** |
  | `cyim --replace` | 1 | **intact** |
  | `cyim --batch` | 1 | **intact** |

  No temp is left behind in any failure case.

- **`buf_save_was_atomic()`** — reports which path the last save took. The two
  paths are indistinguishable from their return value and from the bytes on
  disk, so without this a silent fallback to the non-atomic path is exactly
  the kind of thing that rots unobserved. Not plugin ABI.

### Changed

- **`buf_save_file` is atomic by default, not unconditionally.** Rename
  changes the inode, and for several ordinary files that is worse than the
  problem it solves. Six enumerated conditions take the in-place path instead,
  each because removing it breaks something a user relies on:

  | # | Condition | Why rename is wrong |
  |---|---|---|
  | 1 | Target is a **symlink** | `rename` replaces the link, not its target. Editing a dotfile that points into a dotfiles repo would silently delete the link |
  | 2 | `st_nlink > 1` (**hardlinked**) | Breaks the set; every other name silently keeps the old content |
  | 3 | Target exists and is **not a regular file** | FIFOs, devices, `/dev/stdout` |
  | 4 | Target owned by a **different uid** | Rename hands ownership to the writer — matters most under `sudo`, which is when it is least welcome |
  | 5 | The temp **cannot be created** beside the target | A writable file in a non-writable directory. Discovered by attempting the `O_EXCL` create, not by pre-checking the directory — the pre-check would be its own TOCTOU |
  | 6 | Target platform is **agnos** | No `fchmod`, no uid in its `stat`, and `xfsync` is a whole-system `sync()`. A platform that cannot preserve the mode should not be quietly resetting it |

  The in-place path is **not** a degraded path — it is 1.8.3's `buf_save_file`
  unchanged (loop until every byte lands, `fsync`, check `close`). What it
  cannot offer is the guarantee that a failure leaves the original intact,
  which is precisely what the conditions say cannot be had without breaking
  something the user cares about more.

  **The return contract did not change.** Bytes written on success, negative
  on any failure. No call site needed touching.

- **`CLAUDE.md`'s `--batch` "Atomic" claim is true again**, and now says which
  kinds of failure it covers. 1.8.3 had to weaken it to "atomic with respect
  to *logical* mid-batch failure" because a write failure truncated the file;
  1.8.4 restores the stronger claim for everything outside the in-place set.

- **[ADR 0001](docs/adr/0001-trust-model.md) § 3 is amended.** Its
  symlink-*following* half stands — and is now an explicit condition rather
  than an accident. What no longer holds is the implied consequence that a
  failed write may destroy the file, and the closing sentence ("tools that
  need atomic-write semantics should use a different tool") is no longer true
  as written.

### Why not just call the stdlib's `file_write_atomic`

It ships this exact loop, and 1.8.3 deliberately did not adopt it. Renaming
unconditionally replaces symlinks with regular files, breaks hardlink sets,
discards mode and ownership, and makes a writable file in a non-writable
directory unsaveable. vim answers the same problem with `backupcopy=auto` — a
per-file decision — and that reasoning is what ADR 0006 adopts. cyim ships the
`auto` behaviour **without** vim's knob: the other two settings are "always
break symlinks" and "never be atomic", and neither has a use the enumerated
conditions do not already handle. Per CLAUDE.md's *reference, don't mimic* —
the reasoning is right, the compatibility surface is not something cyim has to
inherit.

### Residuals

- **Extended attributes and ACLs are not preserved** across the atomic path.
  `fchmod` carries the permission bits; xattrs, POSIX ACLs and SELinux labels
  are not copied, and cyim cannot currently *detect* a non-trivial ACL without
  an `xattr` surface the stdlib does not expose. Filed as **R-1a**. Narrow: it
  needs a file with an ACL, owned by the invoking user, not a symlink, not
  hardlinked.
- **agnos still saves in place** (condition 6) and therefore keeps R-1 on that
  target. Its `xfsync` is already a whole-system `sync()`, so crash durability
  there is coarse regardless. Revisit when agnos grows `fchmod` and a
  uid-carrying `stat`.
- **The directory `fsync` is best-effort** — its failure does not fail the
  save. The data is already fsynced and the rename has happened; only the
  ordering guarantee across a power loss is weakened. Failing an otherwise
  complete save because a directory could not be opened would trade a real
  success for a theoretical one.

### Tests

Both the conditions and the fall-through logic were **mutation-tested**.

- `tests/roundtrip.tcyr` **36 assertions** (+13). Asserts the *decision*, not
  just the outcome: a plain file and a nonexistent target take the atomic
  path; a symlink and a hardlinked file take the in-place path, the link is
  **still a link** afterwards, its target got the bytes, and the other
  hardlink name sees the new content. Against a build with the conditions
  removed: **5 failures**.
- `tests/cli_smoke.sh` **122 → 128**. A failed write leaves the original
  byte-identical (`cksum` before/after) and leaves no `.cyimtmp.` behind;
  symlink survives; hardlink stays linked; mode `600` stays `600`; a writable
  file in a `0555` directory still saves.

**The case worth naming.** An earlier draft of `buf_save_file` fell back to
the in-place path on *any* atomic failure — which re-opens the target
`O_TRUNC` and destroys exactly the content the atomic path had just preserved.
Measured against that draft: 100 of 575 bytes survived, i.e. it was no better
than 1.8.2. Only a failed temp **create** may fall back, and
`tests/cli_smoke.sh` now fails if that ever changes.

### Verification

- `cyrius tests` — 21 suites, **1174 assertions** PASS (was 1161), 0 failures.
- `cyrius fuzz` 4/4 · `tests/cli_smoke.sh` **128** · PTY integration smoke all
  PASS · `cyrius lint` 0 warnings · `cyrfmt --check` clean.
- `cyrius smoke` — 4 passed / 9 failed, unchanged: BUG-002, owned upstream.

### Binary

**1,197,536 B** (+32 B vs 1.8.3). `build/cyim_agnos` 1,209,848 B ·
`build/cyim_aarch64` 1,615,272 B.

### Benchmarks

Unmoved — the save path is not covered by `perf.bcyr` and nothing else
changed. `render_build_line_80c_x1000` 252.9 µs, `highlight_buf_1MB_cyrius`
281.6 ms, both inside run-to-run spread.

A save now costs one extra `stat`, one `readlink`, one `fchmod`, a `rename`,
and a directory `fsync` on top of 1.8.3's file `fsync`. Not benchmarked: an
editor save is user-initiated and already dominated by the `fsync` 1.8.3
added.

## [1.8.3] — 2026-08-23

**P(-1) hardening pass: 1 HIGH, 1 MEDIUM, 3 LOW, 3 informational — all five
code findings fixed.** Full write-up in
[`docs/audit/2026-08-23-1.8x-hardening.md`](docs/audit/2026-08-23-1.8x-hardening.md).

The headline is that **every write path in cyim could destroy most of a file
and report success.** `:w`, `:wq`, and all six agent CLI verbs funnel through
one function that treated a short `write(2)` as a completed one.

No feature change. Benchmarks unmoved; the new bounds checks are not
measurable.

### Fixed

- **`buf_save_file` reported a short write as success (audit F-1, HIGH).**
  `write(2)` is permitted to transfer fewer bytes than requested and return
  that count as **success** — under `ENOSPC`, under `RLIMIT_FSIZE`, or when a
  signal lands mid-transfer. The old code called `file_write` once per gap
  segment, tested only `< 0`, and returned the short count **positive**. Every
  caller tests `< 0`, so the editor cleared its modified flag and the CLI
  exited 0.

  Measured before the fix — 575-byte payload, `RLIMIT_FSIZE` = 100 bytes:

  | verb | exit code | on disk | lost |
  |---|---:|---:|---:|
  | `cyim --write` | **0** | 100 B | 475 B |
  | `cyim --replace` | **0** | 100 B | 475 B |
  | `cyim --batch` | **0** | 100 B | 475 B |

  This also made a **documented guarantee false**: `CLAUDE.md` says of
  `--batch` *"Atomic — failure mid-batch leaves FILE untouched on disk."* True
  of a logical mid-batch failure, false of a write failure — the file is
  opened `O_TRUNC`, so by the time the write fails the original is gone. The
  wording is corrected in this cut.

  New `_buf_write_all` loops until every byte lands and treats `w == 0` as
  `-EIO` (no forward progress — retrying hangs). `buf_save_file` now also
  `fsync`s and checks `close`, because NFS and friends surface write errors at
  one of those two points rather than at `write`. **All three verbs now exit 1
  with `save failed`**, and an unconstrained write is still byte-exact.

  ⚠ **The save is still not atomic** — the caller is now told, but a failure
  part way through still leaves a truncated file. The stdlib's
  `file_write_atomic` would fix that, and was deliberately not adopted:
  temp-file-plus-rename changes the inode on every save, breaking hardlinks,
  discarding the target's permissions, and failing where the user can write
  the file but not create a sibling. It also contradicts
  [ADR 0001](docs/adr/0001-trust-model.md) § 3, which *accepts* write-in-place
  semantics on the grounds that they match vim's default. That is an
  ADR-level call, recorded as residual R-1 rather than made in a patch cut.

- **`.cyimrc` palette values were not range-checked, and reached a buffer
  index (audit F-2, MEDIUM).** Both the guide and the parser's own header say
  a palette value is "0..255, or -1". Nothing enforced it, and the value flows
  to `_render_u16_ascii`, which fills an 8-byte scratch **backward from index
  7**. `palette.keyword = 999999999999999` drove that index to **-8** — a
  stack write below the buffer — and returned 15, so the colour escape wrote
  24 bytes into the **12 bytes `render_build_line` reserves** for it.
  Measured: `render_build_line(..., out_max=120)` returned `pos = 122`.

  Fixed in two layers: `_cyimrc_palette_valid` rejects out-of-range values at
  the config boundary (checked once, before the ten-key dispatch, so an
  eleventh key cannot forget it), and `_render_u16_ascii` clamps its own input
  to 0..999 — the layer that makes the caller's 12-byte reservation *true*
  rather than *true-if-someone-else-checked*.

- **Two render scratch buffers were bounded by terminal geometry rather than
  by their own size (audit F-3, LOW — latent).** `_render_cmdline`'s
  `line[2048]` was bounded by `cols - 1` and `_render_leaf_status`'s
  `sbuf[1024]` by the window width. `ws_col` is a `u16`, so a terminal may
  claim 65535 columns. Not reachable today — `scr_cols` is a hardcoded 80 on
  Linux/macOS, and `tty_winsize` is consulted only under agnos — but
  "resize-aware rendering" has been a named roadmap item since 1.7.4 and
  consists precisely of wiring `tty_winsize` into `scr_cols`. Fixed before the
  feature that would make it live.

- **`_cmd_ls_put_int`'s scratch held 16 of the 19 digits an i64 can produce
  (audit F-4, LOW — unreachable).** Sized to 24. Callers pass buffer indexes
  so it could not be reached; filed and fixed because it is **the same
  slot-vs-domain mistake that made `cyim-lsp`'s `var argv[4]` a live bug**
  (BUG-002), found here by looking for the shape rather than the symptom.

- **`_cyimrc_parse_int` wrapped i64 instead of rejecting absurd input (audit
  F-5, LOW).** `12345678901234567890123` parsed to `4807115922877859019`.
  Compounding with F-2, a wrapped value can land *inside* a range check and be
  accepted as legitimate. Digits capped at 9.

### Changed — documentation that disagreed with the code

- **`CLAUDE.md` asserted a path-validation control that ADR 0001 explicitly
  declines (audit F-6).** Security-hardening item 6 read *"`:e <path>`
  validates; no `../` escape from project root in restricted mode."* None of
  that exists, and per ADR 0001 none of it is supposed to — cyim is an
  interactive editor for one local user, not a privilege boundary, and there
  is no restricted mode. A checklist item describing a control nobody built is
  worse than no item: it makes every future audit tick an empty box. Rewritten
  to name ADR 0001 as the authority and to state what the audit should
  actually check there.

- **`CLAUDE.md`'s `--batch` "Atomic" claim** is now stated precisely: atomic
  with respect to *logical* mid-batch failure, not to write failure.

- **`docs/guides/usage.md` claimed `:set tabstop=N` "controls display"
  (audit F-8).** It never has — the value is stored and not read.
  `cyimrc.md` has said "storage only today; render integration deferred" all
  along and the two pages disagreed. Corrected, pointing at the guide that was
  already right.

### Added — documentation

- **[ADR 0005 — `.cyimrc` is loaded from the cwd, and that is a trust boundary
  ADR 0001 does not cover](docs/adr/0005-cyimrc-cwd-trust-boundary.md)**
  (status: **Proposed**). ADR 0001 groups `.cyimrc` with stdin and typed paths
  as things "the user" supplies. `cyimrc_load()` reads `./.cyimrc` — so the
  file arrives with whatever directory the user is in. Clone a repo, open a
  file, and you have applied that repo's configuration. This is vim's `.exrc`
  problem, which vim answers with `exrc` + `secure`, off by default.

  The memory-safety half is fixed above and was never a trust question — a
  trust model may say "any colour the config names is allowed"; it cannot say
  "an out-of-range integer may corrupt the render buffer." The *policy* half
  is left Proposed with four costed options, because it is not urgent (the
  whole surface is ten colour indexes; the worst a hostile config achieves is
  the wrong colour) and should not be left open either (`cyimrc.md` names
  keymaps as an M4 candidate, and **a keymap accepted from a directory you
  just cloned is a different proposition from a colour**). ADR 0001 carries an
  amendment note pointing here.

- **[`docs/adr/README.md`](docs/adr/README.md) and
  [`docs/adr/template.md`](docs/adr/template.md)** — both required by
  CLAUDE.md's documentation structure and both missing since the tree was
  scaffolded. Five ADRs existed with no index.

- **[`docs/architecture/README.md`](docs/architecture/README.md)**, plus two
  notes written out of audit findings that turned out to be architectural
  rather than local:
  - **[002 — Routing and loading are two tables that must agree](docs/architecture/002-routing-and-loading-are-two-tables.md).**
    Why a language missing from `hl_grammar_name` gets *no* grammar rather
    than a slow path (`highlight_init` sets vyakarana's
    `_grammars_bootstrapped`, turning the library's own fallback off), and why
    the 1.8.2 guard has to compare tables instead of calling the loader —
    under `cyrius test` the harness binary has no `grammars/` beside it, so
    `highlight_init` bails early, the cwd fallback loads everything, and a
    runtime check passes no matter what the table says. The masking mechanism
    is the same one that hid the original bug.
  - **[003 — The renderer is byte-oriented, not codepoint-oriented](docs/architecture/003-render-is-byte-oriented.md).**
    C1 pass-through, no double-width handling, and no combining-character
    handling are one decision, not four gaps. Includes the "do not do this"
    warning that the audit's own first instinct earned: adding `0x80`–`0x9F`
    to `render_ctrl_substitute` looks like a two-line hardening patch and
    breaks every non-ASCII file cyim can open, because that range overlaps
    UTF-8 continuation bytes.

### Tests

Every new assertion was **mutation-tested** — run against the pre-fix source
and confirmed to fail.

- `tests/cyimrc.tcyr` **23 → 50 assertions**. Range accept/reject at `-1`,
  `0`, `255`, `256`, `-2`, `999999999`; 23-digit runs rejected rather than
  wrapped; `_render_u16_ascii` never exceeding 3 digits, `_render_emit_fg`
  fitting its 12-byte reservation, with **canary bytes** past the write
  window; and a pipeline backstop that `render_build_line[_naked]` never
  reports past `out_max`. 7 failures against 1.8.2's source.
- `tests/cli_smoke.sh` **118 → 122**. `--write` and `--replace-all` under
  `ulimit -f 1` must exit non-zero, plus a control case asserting an
  unconstrained write is still byte-exact — without it, both cases would also
  pass against a build that simply failed every save. 2 failures against
  1.8.2's source.

**One test was rewritten mid-audit for being vacuous.** The sink-side F-2
check was first written against `render_build_line` with a fixture line and
*passed* against the unfixed source: whether the overflow appears depends on
where token boundaries happen to fall relative to `byte_cap`, which is
incidental. It now asserts at `_render_u16_ascii`, the function whose contract
was violated. A fixture that *usually* overflows is a test that *usually*
catches the regression.

### Verification

- `cyrius tests` — 21 suites, **1161 assertions** PASS (was 1136), 0 failures.
- `cyrius fuzz` 4/4 · `tests/cli_smoke.sh` 122 · PTY integration smoke all
  PASS · `cyrius lint` 0 warnings · `cyrfmt --check` clean · `cyrius audit`
  clean.
- `cyrius smoke` — 4 passed / 9 failed, unchanged: BUG-002, owned upstream in
  `cyim-lsp`.

### Binary

- **`build/cyim`** (CYRIUS_DCE=1): **1,197,504 B** — +4,120 B vs 1.8.2's
  1,193,384 B, for the bounds checks and the reworked save path.
- **`build/cyim_agnos`**: 1,205,728 B · **`build/cyim_aarch64`**: 1,615,240 B.

### Benchmarks

The audit added bounds checks to the two hottest paths in the editor
(`render_build_line` runs per line per frame), so "did the guards cost
anything" is a real question. **No:** every delta is inside this suite's
run-to-run spread.

| Bench | 1.8.2 | 1.8.3 | Δ |
|---|---:|---:|---:|
| `render_build_line_80c_x1000` | 252.2 µs | 251.8 µs | −0.2 % |
| `highlight_buf_1MB_cyrius` | 281.4 ms | 281.1 ms | −0.1 % |
| `buf_fill_10MB` | 122.0 ms | 122.5 ms | +0.4 % |
| `search_forward_10MB_worst_case` | 101.6 ms | 102.0 ms | +0.4 % |

Not covered by any bench: `buf_save_file` now `fsync`s before reporting
success. That is a real per-save cost and a deliberate trade — reporting
success before the data is durable is reporting a guess.

## [1.8.2] — 2026-08-23

**Catch-up cut: toolchain, deps and vendored stdlib all pulled to current — and
two things found underneath.** Every pin in the tree had drifted behind its
upstream: the toolchain by 17 patches, darshana by a major, vyakarana by two
minors, and `grammars/` by everything vyakarana shipped since 2.2.3.

Closing them turned up more than the bump: **34 of cyim's 45 routed languages
had no syntax highlighting at all** (regression since 1.6.2, fixed here), and
**BUG-002 is root-caused** to a slot-vs-byte buffer in the cyim-lsp bundle. The
highlighting fix is the one user-visible behaviour change in this cut.

### Changed

- **cyrius toolchain pin `6.5.18` → `6.5.35`** in `cyrius.cyml
  [package].cyrius`. The wrapper had been on 6.5.35 for a while, so every build
  was emitting the pin-drift warning. Nothing in the 17-patch span breaks cyim's
  source; the two that touch how this repo is *worked on* rather than what it
  compiles to:
  - **6.5.28 made `cyrius fmt` rewrite files in place** (it was stdout-only;
    `--dry` is now the report-only mode). Anything piping `cyrius fmt f.cyr >
    f.new` must move to `--dry`. cyim has no such script — the only fmt use here
    is `--check`.
  - **6.5.28 also gave `cyrfmt` parenthesis tracking**, which it never had, so
    three files that passed `--check` under 6.5.18 no longer do. Reformatted:
    `src/cli.cyr`, `src/plugins/lsp_glue.cyr`, `tests/plugin.tcyr` — whitespace
    only, seven continuation blocks moving from align-under-open-paren to the
    canonical 2-per-paren indent. Same class of toolchain-driven reformat as
    1.7.2's, and the same non-event.

- **`darshana` `0.8.2` → `1.0.0` — the API freeze.** 1.0.0 is byte-identical to
  0.9.4; what cyim actually picks up is the code-shaped content of 0.9.0–0.9.3,
  and the promise that the 29 functions and 37 constants it enumerates stop
  moving. The relevant three:
  - **0.9.1** carried darshana's own pin to 6.5.35 — the same toolchain cyim now
    pins, so the bundle and its consumer agree again.
  - **0.9.2** fixed an **aarch64-Linux** defect that cyim was exposed to: a local
    `SYS_IOCTL = 16` inside darshana's arch-blind `CYRIUS_TARGET_LINUX` gate
    shadowed the stdlib's arch-aware definition, so all five ioctl callsites
    (`tty_raw`, `tty_cooked`, `tty_winsize` ×2, `tty_isatty`) issued syscall 16 —
    which on aarch64 is `fremovexattr`, not `ioctl`. Raw mode, cooked restore and
    window-size query would each have failed at runtime on the Pi. Latent on the
    x86_64 dev host; live on the out-of-band aarch64 target, which is why the
    `--aarch64` cross-build is re-verified below.
  - **0.9.3** made two deliberate pre-freeze **breaks**, neither of which cyim
    trips. `tty_dec_buf` and `tty_sgr_reset_buf` gain a `-1` return for a
    negative `pos`: cyim's nine `tty_dec_buf` callsites (`src/render.cyr`,
    `src/main.cyr`, `tests/tty.tcyr`) all pass a non-negative compile-visible
    offset. The four `AGNOS_*` constants became `_AGNOS_*`: cyim references
    none. Checked by inventorying every `tty_*` / `tio_*` / `TIO_*` / `TTY_*`
    symbol cyim names — 27 distinct, all still frozen public surface.

- **`vyakarana` `2.2.3` → `2.4.0`**, and **`grammars/` re-synced to match**. All
  45 bundled grammar files cyim ships were stale against upstream; every one of
  them changed. The user-visible half is fixes to grammars cyim highlights every
  day — markdown treated `"` and `'` as errors (any prose with a quotation mark
  or an apostrophe emitted error tokens), Go raw strings and struct tags fell
  through to `TK_ERROR`, C block comments had no rule, and markdown prose now
  coalesces UTF-8 instead of erroring per byte. 2.4.0's five chunk-boundary
  fixes are latent here — cyim tokenizes whole buffers — but they land if
  incremental re-tokenization ever does.

- **`lib/` (vendored stdlib) re-synced to the 6.5.35 snapshot** via
  `cyrius lib sync --full` — 108 modules, an exact mirror. `lib/async_macos.cyr`
  is new (6.5.27 gave macOS a real kqueue reactor).

- **`lib/agnosys.cyr` deleted.** cyrius **retired it from the stdlib at
  6.2.37**; `lib sync` copies but does not prune, so it had ridden along in
  cyim's tree ever since, and `cyrius.lock` was still hashing it. cyim never
  referenced it. This is the same stale-vendored-module trap that bit `cyim-lsp`
  at 1.5.2 with `lib/json.cyr`, from the same cause.

- **`cyim-lsp` holds at `1.5.2`** — already the latest tag. See **Investigated**
  for why the next one matters.

### Fixed

- **34 of 45 routed languages were never highlighted.** `src/lang.cyr` says
  which languages cyim *routes*; `src/highlight.cyr`'s `highlight_init()` says
  which grammars it *loads*. v1.6.2 grew the first from 11 languages to 45 and
  left the second at its original 11. Go, SQL, HTML, CSS, C++, Java, Ruby, PHP,
  Lua, TOML-adjacent `.cyml`, Dockerfiles, Makefiles — all routed correctly to a
  grammar name, and all rendered uncolored.

  What made it silent rather than loud is the flag: `highlight_init()` sets
  vyakarana's `_grammars_bootstrapped = 1` to suppress the library's own
  cwd-relative `bootstrap_grammars()`, which loads all 46. So an omission here
  does not fall back to a slower path — it gets **no grammar**, and
  `tokenize_stream_new` returns 0, and `highlight_buf` returns 0, and the render
  path treats that as "draw uncolored bytes", which is also exactly what it does
  for a genuinely unknown file type. There is no error anywhere in that chain.

  It survived every gate because the only test touching this path,
  `tests/highlight.tcyr`, **deliberately does not call `highlight_init()`** — its
  header says so: it exercises the cwd fallback, where vyakarana's bootstrap
  loads all 46 and the gap cannot appear. The test suite runs from the project
  root, which has `grammars/`. The bug only exists on the path a *user* takes.

  Measured A/B against a binary built from 1.8.1's `src/highlight.cyr`, both run
  from `/tmp` (a cwd with no `grammars/`), driving the real editor under a pty:

  | file | 1.8.1 | 1.8.2 |
  |---|---|---|
  | `hlchk.go` | 0 colors | keyword / string / operator |
  | `hlchk.sql` | 0 colors | keyword / number / operator |
  | `hlchk.qasm` | 0 colors | keyword / number |
  | `hlchk.cyr` | keyword / number / operator | unchanged |

  `cyrius` was one of the original 11, which is why day-to-day editing of cyim's
  own source never showed the problem.

  **Fix:** the load list is now a table — `hl_grammar_name(i)` over
  `HL_GRAMMAR_COUNT = 46` — and `highlight_init()` loops it. Data rather than 46
  call sites specifically so the invariant is checkable in-process:
  `tests/lang.tcyr` now asserts both directions — every `lang_name(i)` appears in
  the load table, and every load-table entry is a grammar `grammars/` actually
  ships. Both assertions were mutation-tested (drop a routed language → 2
  failures; point an entry at a grammar that isn't shipped → 2 failures).

  The guard deliberately compares tables rather than calling
  `tokenize_stream_new`, because a runtime check cannot work here: under
  `cyrius test` the harness binary lives in a temp dir, `_hl_resolve_dir()`
  answers 0, `highlight_init()` returns before setting the flag, and vyakarana's
  cwd bootstrap loads all 46 — masking exactly the gap being tested. That
  masking is why this went unnoticed for six minor versions, so the guard had to
  be built to be immune to it.

  Cost: `highlight_init()` now loads 46 grammars instead of 11 — **1.95 ms vs
  0.42 ms**, measured, so about **+1.5 ms once** at editor start-up. vyakarana's
  own bootstrap does the same 46 loads; cyim was paying less only by being
  broken.

- **`src/lang.cyr`'s header comment claimed `dockerfile` / `makefile` route to
  `"plain"`** — true only through v1.6.3. v1.6.4 added `lang_basenames` and made
  `detect_language_from_path` probe it *before* the extension table. Stale
  shipped comment, and the source of `cyrius lint`'s one untracked-deferral note
  on the file ("filename detection is a future bite" — it shipped two years of
  cuts ago). Corrected; lint is clean.

- **CI could not install the toolchain, so every run died at `cyrius deps`.**
  Both `.github/workflows/ci.yml` and `release.yml` unpacked the release tarball
  by hand into a flat `~/.cyrius/{bin,lib}` — the layout the toolchain used
  before it grew `versions/`. `cyrius deps` resolves a dep bundle's sidecar
  stdlib leaves out of the **version-pinned snapshot**, so the next step always
  failed with:

  ```
  error: cyrius.cyml pins version 6.5.35 but it is not installed
    at $HOME/.cyrius/versions/6.5.35/lib
    run: cyrius install 6.5.35
  ```

  Reproduced locally by rebuilding the workflow's exact layout in a sandboxed
  `HOME` — the flat layout gives that error verbatim; recreating
  `versions/<pin>/{bin,lib}` resolves all three deps.

  Both workflows now delegate to the **upstream installer**, the shape patra's
  CI uses:

  ```sh
  CYRIUS_VERSION="$(grep '^cyrius = ' cyrius.cyml | head -1 | sed 's/cyrius = "\(.*\)"/\1/')"
  curl -sSfL "https://raw.githubusercontent.com/MacCracken/cyrius/${CYRIUS_VERSION}/scripts/install.sh" \
    | CYRIUS_VERSION="$CYRIUS_VERSION" sh
  ```

  `install.sh` lays out `versions/<v>/{bin,lib,programs}`, writes `current`, and
  points `~/.cyrius/{bin,lib}` at the active version. Two things fall out of the
  change beyond the fix:

  - **The download is verified now.** `install.sh` fetches the `.sha256`,
    fails closed when no SHA-256 tool exists, and checks the release signature.
    The hand-rolled `curl -sLO` did none of that, and swallowed every copy
    error behind `2>/dev/null || true` — which is why a layout that produced no
    working toolchain still reported success.
  - **The installer is pinned to the tag, not `main`.** An immutable ref, and
    `install.sh` carries the release signing pubkey for exactly the version it
    installs (its CVE-13 note). The version itself is still read from
    `[package].cyrius`, so CLAUDE.md's "no hardcoded toolchain version in YAML"
    rule holds.

  A **`Verify toolchain layout`** step now asserts
  `~/.cyrius/versions/<pin>/lib` exists immediately after install, so the next
  packaging regression fails where it happens instead of surfacing two steps
  later as a confusing dep error.

  The repaired pipeline was run end-to-end in a clean sandbox against a real
  `install.sh` fetch and a from-scratch `cyrius deps` — layout, deps, fmt,
  build, ELF, lint, test (21/21), fuzz (4/4), bench, CLI smoke (118), PTY
  integration smoke, and DCE parity all green, plus the `security` and `docs`
  jobs.

- **Two CI gates that never existed, both of which this cut needed.**
  - **No format gate at all.** cyim has never checked formatting in CI, which is
    how three files sat unformatted until this release noticed. Added as a
    per-file loop over `src/`, `src/plugins/`, `tests/` and `fuzz/` —
    deliberately *not* `cyrfmt --check src/*.cyr`, because cyrfmt reads only
    `argv[1]` and silently ignores the rest, so the glob form checks one file
    and exits 0 (patra's CI carries the same warning after libro sat green over
    five unformatted files that way).
  - **`tests/cli_smoke.sh` was never run.** 118 assertions over the six
    one-shot agent verbs and every modifier — the `daimon` consumer contract
    CLAUDE.md commits to — and CI never executed them. Added.

  The `Lint` step also now covers `src/plugins/*.cyr`, which had never been
  linted despite being a third of the LSP consumer surface.

### Added

- **`openqasm` language routing** (`src/lang.cyr`). vyakarana 2.3.5 added an
  OpenQASM 2.0 + 3.x grammar, taking its bundle from 45 to 46; cyim's routing
  table is what turns a bundled grammar into a highlighted file. `LANG_COUNT`
  45 → 46, `lang_name(45)` → `"openqasm"`, `lang_exts(45)` → `".qasm"`.
  Append-only, so every existing index keeps its slot. +4 assertions in
  `tests/lang.tcyr` — and, thanks to the fix above, it actually highlights.

- **`hl_grammar_name(i)` / `HL_GRAMMAR_COUNT`** (`src/highlight.cyr`) — the
  grammar load list as data, described under **Fixed**. Not a plugin ABI
  addition; internal to the highlight module.

### Removed

- **`tests/cyim.bcyr`** — a scaffold stub, untouched since the initial commit,
  that calls a `bench(name, fp, iters)` helper which does not exist in any
  cyrius `lib/bench.cyr` (the real API is `bench_new` / `bench_start` /
  `bench_stop`). It has therefore never compiled, and it benchmarked a function
  whose body is `return 0;`. Invisible because CI runs `cyrius bench
  tests/perf.bcyr` by name; only `cyrius audit`, which sweeps every `.bcyr`,
  ever reached it — and its failure is what surfaced this. `tests/perf.bcyr` is
  and remains the bench suite. `cyrius audit` now completes clean.

### Investigated — BUG-002 is root-caused: `var argv[4]` is sized in slots, not bytes

`tests/smcyr/lsp_fold.smcyr` has reported **4 passed / 9 failed** since 1.8.1,
with `lsp_client_start_default()` answering -1. It still does after this cut —
the fix is not cyim's to make — but it is no longer unowned.

**The defect is `cyim-lsp/src/subprocess.cyr:180`, `var argv[4]`.** In Cyrius
that reserves **four bytes**; `_lsp_proc_exec` then stores up to four 64-bit
pointers into it, so `lsp_client_start_default()`'s
`("/usr/bin/env", "cyrius-lsp", 0)` writes bytes `[0, 24)` into a 4-byte stack
slot. `execve` gets a clobbered `argv`, fails, and the child falls through to
its own `sys_exit(127)`. `var fallback[1]` eleven lines down is the same bug.

Narrowed with a four-step diagnostic against the unmodified 1.5.2 bundle,
answering the "spawn or handshake?" question the issue doc opened with: spawn
**succeeds** (real pid, both pipe writes return their full byte counts), the
read returns **0 — EOF**, and the reaped child's status is **exit 127, no
signal**, with *nothing* on stderr. That last detail is the tell: had `execve`
taken and `env` merely failed to find `cyrius-lsp`, `env` would have printed
`env: 'cyrius-lsp': No such file or directory` first. Confirmed by construction
— a harness re-implementing the spawn byte-for-byte except `argv[4]` → `argv[32]`
and `fallback[1]` → `fallback[8]`, linked against the same bundle for everything
else, gets a 397-byte `initialize` response on the first try and finally shows
the server's stderr banner.

**Why it looked like a mystery:** this is the same bug class the 1.5.2 audit
already fixed once *in this file* — `lsp_proc_close`'s `var status_buf[1]`, whose
fix comment 150 lines up even names the mechanism ("latent before cyrius 6.3.13
moved locals onto the stack behind a guard page"). That sweep caught the reap
buffer and missed the exec buffer. 6.3.13 is also why the failure became
deterministic, and cyim's pin crossed it at 1.8.1 (`6.2.36 → 6.5.18`) — exactly
when the smoke was first seen failing. The 1.5.0 control run reproduced the same
4/9 because it varied the *bundle*, not the *toolchain*.

**Fix is a `cyim-lsp` cut**; cyim picks it up with a `tag` bump and no source
change, as at 1.8.1. cyim's own tree was swept for the same class during this
cut — every `var NAME[N]` in `src/`, `tests/` and `fuzz/` later accessed via
`load64`/`store64`, checked against its maximum written offset — with **zero
findings**. Full write-up:
[`docs/development/issues/archive/2026-08-11-lsp-fold-smoke-handshake.md`](docs/development/issues/archive/2026-08-11-lsp-fold-smoke-handshake.md).

The structural half of BUG-002 is untouched and still stands: `cyrius smoke` is
not a step in `.github/workflows/ci.yml`, which is why a dead feature sat
unobserved. Fixing `argv` makes the harness pass; it does not make anyone watch
it.

### Binary

- **`build/cyim`** (CYRIUS_DCE=1): **1,193,384 B** — **+17,528 B** vs 1.8.1's
  1,175,856 B. Not attributed further: the pin moved 17 patches, vyakarana moved
  two minors with real scanner additions, and the whole stdlib snapshot was
  replaced. 526 unreachable fns NOPed (126,718 B).
- **`build/cyim_agnos`**: **1,205,696 B** (+21,680 B) — static x86-64 ELF64,
  still passes the file-type gate in agnos's `scripts/burn/stage-tools.sh`.
- **`build/cyim_aarch64`**: **1,615,208 B** — ARM aarch64 ELF64. Cross-build
  re-verified this cut specifically because of darshana 0.9.2's ioctl fix.

### Tests

- `cyrius tests` — **21 suites, 1136 assertions PASS, 0 failures** (was 1129;
  +4 openqasm routing, +3 the routing↔loading drift guard).
- `cyrius fuzz` — **4/4 PASS**. Re-run per CLAUDE.md's toolchain-bump rule, which
  is the gate that matters here: 6.3.13's guard-paged stack turns a latent
  undersized `var buf[N]` into a segfault, and this cut replaced every vendored
  module under the harnesses.
- `tests/cli_smoke.sh` — **118 PASS**.
- `tests/integration_smoke.py` — all PASS (PTY-driven + headless-subprocess).
- `cyrius smoke` — **4 passed / 9 failed**, unchanged. BUG-002, above.
- `cyrius audit` — clean (fmt / lint / docs / tests / bench). It had been
  failing on the dead `tests/cyim.bcyr` stub removed above; "100 undocumented
  public fns" remains as an advisory, unchanged.
- **CI pipeline** — replayed end-to-end in a sandboxed `HOME` against a real
  `install.sh` fetch and a from-scratch `cyrius deps`, plus the `security` and
  `docs` jobs run against the tree. All green. See **Fixed**.
- `cyrius lint` — 0 warnings across `src/` + `src/plugins/`.
- `cyrfmt --check` — clean after the three reformats noted above.

### Benchmarks

`tests/perf.bcyr`, 9 benches, vs the 1.6.8 closeout baseline. **Read the
absolute deltas loosely**: cyrius 6.5.19 fixed the bench framework to measure and
subtract the timer floor (1.330 µs/clock-read here), so the 1.8.2 column is
measuring something slightly different from the 1.6.8 one.

| Bench | 1.6.8 | 1.8.2 | Δ |
|---|---:|---:|---:|
| `highlight_buf_1MB_cyrius` | 307 ms | **281 ms** | **−8%** |
| `highlight_buf_cache_hit_x1000` | 17 µs | 17.4 µs | +2% |
| `render_build_line_80c_x1000` | 265 µs | 252 µs | −5% |
| `buf_fill_1MB` | 13.5 ms | 11.6 ms | −14% |
| `buf_fill_10MB` | 140 ms | 122 ms | −13% |
| `buf_move_10K_cycles_10MB` | 49 ms | 43.8 ms | −11% |
| `search_forward_10MB_worst_case` | 106 ms | 102 ms | −4% |
| `search_forward_10MB_worst_case_ic` | 167 ms | 161 ms | −4% |

The one worth naming is **cold tokenize**: 1.6.1 took a documented +21%
(253 → 307 ms) when vyakarana 2.0.0 replaced the single-call `tokenize_source`
with the streaming primitive, on the reasoning that cyim pays the per-call alloc
overhead without getting the streaming benefit. vyakarana 2.4.0 gives about half of it
back unprompted. Still above the 1.5.3 figure (253 ms); the trade stands as
documented.

Not in the table because it is not a `perf.bcyr` bench: `highlight_init()` now
loads 46 grammars rather than 11 — **1.95 ms vs 0.42 ms**, a one-time
**+1.5 ms** at editor start-up, which is what the highlighting fix costs.

## [1.8.1] — 2026-08-11

**The agnos build works again.** 1.8.0 shipped cyim onto agnos; this restores
the ability to *rebuild* it. `cyrius build --agnos src/main.cyr` had been failing
inside the vendored `cyim-lsp` bundle, so `stage-tools.sh --build` in the agnos
repo could not regenerate `/bin/cyim` and the rootfs kept whatever stale binary
was already staged. Patch cut: the editor's own behaviour is unchanged on every
target, and LSP remains Linux/macOS-only exactly as before.

Fix-only cycle — dep bump (`cyim-lsp` 1.5.0 → 1.5.2), toolchain pin bump
(cyrius 6.2.36 → 6.5.18), and the two classes of latent breakage that pin bump
exposed. **No cyim source change was required for the agnos fix itself**:
`cyim_lsp_init()` in `src/plugins/lsp_glue.cyr` already registered nothing under
`--agnos`, so the gate only had to land upstream.

### Fixed

- **`cyrius build --agnos src/main.cyr` was broken, and `/bin/cyim` in the agnos
  rootfs could not be regenerated.** The build failed with
  `error:lib/cyim-lsp.cyr:459: 'sys_waitpid' expects 1 argument, got 3`, so
  `stage-tools.sh --build` in the agnos repo printed `ERROR: cyim (agnos) build
  failed` and shipped whatever stale binary was already staged.

  The defect was entirely inside the vendored dep: agnos's `sys_waitpid(pid)`
  takes one argument and returns the child's exit code directly, against Linux's
  three-argument `sys_waitpid(pid, statusp, options)`, and cyim-lsp's
  `lsp_proc_close` used the Linux shape unconditionally. cyrius only *warned*
  about a wrong argument count until **6.5.1** made it a hard error — which is
  why this surfaced now rather than when it was written. Fixed upstream and
  picked up here as **`[deps.cyim-lsp]` 1.5.0 → 1.5.2**; no cyim source change
  was required, because `cyim_lsp_init()` in `src/plugins/lsp_glue.cyr` already
  registers nothing under `--agnos`.

  1.5.2 also gates the rest of the spawn half (`sys_fork` / `sys_execve` /
  `sys_dup2` — none of which agnos has) behind matched `#ifdef` / `#ifndef
  CYRIUS_TARGET_AGNOS` definitions rather than leaving it unreachable, and
  exposes `LSP_HAVE_SUBPROC` / `lsp_have_subproc()`. LSP remains Linux/macOS
  only; cyim runs on agnos as a plain editor, unchanged.

- **10 of 21 test files did not compile** after the toolchain bump, all from
  missing `include`s that had been latent for as long as they existed. Nine
  (`dot`, `insert`, `buflist`, `plugin`, `window`, `undo`, `visual`, `command`,
  `search`) include `src/mode.cyr` without its `src/marks.cyr` prerequisite —
  mode's `KEY_M` / `KEY_QUOTE` prefix dispatch calls `marks_set` / `marks_get` /
  `marks_set_global` / `marks_get_global`, and the compiler is single-pass.
  `dispatch.tcyr` additionally reached into buflist, window and command
  (`bl_*`, `window_*`, `editor_*_leaf`, `_cmd_find_path`,
  `_buf_load_file_into_active`) while declaring only buffer / plugin / mode.
  Harmless while undefined functions were warnings; a hard failure now that
  cyrius refuses to emit a binary with reachable undefined ones. Includes added
  in `src/main.cyr` order. Suite **1129 assertions across 21 files, 0 failed**
  (was 11 files passing, 10 failing to compile).

### Changed

- **Toolchain pin cyrius `6.2.36` → `6.5.18`** (current release), with vendored
  `lib/` re-synced via `cyrius lib sync --full` (107 modules). This clears the
  shadow warning — 8 bundled libs were behind the pin (`bayan` 1.0.1, `sakshi`
  2.3.0, `sigil` 3.7.13, `sandhi` 1.6.2, `yukti` 2.2.5, `patra` 1.11.2, `mabda`
  3.1.1, `sankoch` 2.3.1) — and the pin-drift warning. Both builds now complete
  with **zero warnings**.

  ⚠ `cyrius lib sync --full` copies the **stdlib** and leaves `lib/<dep>.cyr`
  alone; what re-materializes a dep is `cyrius build` after the tag moves. The
  two operations are independent and both were needed here.

### Verification

`cyrius build` and `cyrius build --agnos` both OK, zero warnings. Tests **21
files / 1129 assertions, 0 failed**. Fuzz **4 harnesses passed** (10K random
buffer ops, 5K keystrokes, 100×1KB tokenizer buffers) — the check that matters
after a bump, since cyrius 6.3.13 moved function-local `var X[N]` onto a
guard-paged stack and detonates latent undersized buffers that used to be
benign. PTY integration smoke passed; DCE parity build byte-identical
(1175856 bytes) with the smoke re-run green; CLI smoke 118 passed; bench harness
compiles and reports; `cyrius lint` 0 non-cosmetic warnings across `src/`.

⚠ **Known failure, pre-existing and not from this cut:** `cyrius smoke`
(`tests/smcyr/lsp_fold.smcyr`) reports **4 passed, 9 failed** —
`lsp_client_start_default()` answers -1, so the spawn-plus-`initialize`
handshake against a real `cyrius-lsp` does not complete. Pinning
`[deps.cyim-lsp]` back to **1.5.0** reproduces the identical 4/9 split, so this
predates the 1.5.2 bump rather than being caused by it. It is the host/Linux
path, unrelated to the agnos gate. The server is not the fault: `cyrius-lsp` is
on PATH, answers a hand-fed `initialize` with a well-formed frame, and writes
its startup banner to stderr rather than polluting the stdout protocol stream.
`cyrius smoke` is not a CI gate, which is how it drifted to failing unnoticed
while `docs/development/state.md` still recorded "13 PASS". Left open for its
own investigation rather than folded into a fix-only patch cut, and tracked as
**BUG-002 (P2)** in [`docs/development/roadmap.md`](docs/development/roadmap.md)
§ Open Bugs, with a full issue doc at
[`docs/development/issues/archive/2026-08-11-lsp-fold-smoke-handshake.md`](docs/development/issues/archive/2026-08-11-lsp-fold-smoke-handshake.md).

### Binary

- **`build/cyim`** (CYRIUS_DCE=1): **1,175,856 B** — **−50,848 B** vs 1.8.0's
  1,226,704 B. Attributed to the toolchain pin crossing three minors
  (6.2.36 → 6.5.18) plus the dep bump; not broken down further, since the delta
  is the sum of everything 6.3/6.4/6.5 changed in codegen rather than one
  identifiable win.
- **`build/cyim_agnos`**: 1,184,016 B — static x86-64 ELF64, passes the
  file-type gate in `stage_one` (agnos `scripts/burn/stage-tools.sh`).

## [1.8.0] — 2026-07-08

**cyim runs on AGNOS — full-screen on the framebuffer console, or an ed/ex line
editor.** First `cyrius build --agnos src/main.cyr` that emits + runs; unblocks
cyim in the agnos-dev Docker toolset (`agnosticos/docker/build-dev.sh`).
Verified on the real kernel under QEMU (typed via `sendkey` → hardware Set-1
scancodes) and under mirshi (≥ 1.11.0, emulated `kbscan#42`); Linux/macOS builds
byte-unchanged.

### Added

- **Full-screen editor on agnos** (`src/agnos_kbd.cyr`, new). agnos has no
  termios raw mode — its per-key channel is `kbscan#42`, a non-blocking drain of
  the kernel's raw Set-1 scancode ring. The new module polls it, tracks
  shift/ctrl/caps from make/break codes, and reverse-maps scancodes to the exact
  byte stream a raw terminal delivers (printable ASCII, `ESC`, `CR`, `DEL`, `TAB`,
  Ctrl-letters, `ESC[A/B/C/D` arrows) — so the existing `editor_feed` drives
  full-screen unchanged. `run_editor` skips the `tty_raw` gate on agnos, sizes to
  the framebuffer console via `winsize#60`, and renders with the ANSI the agnos
  fb console already parses (absolute `CUP`, `ED`, `SGR`). QEMU proof: `i`→insert,
  type, `ESC`, `:wq` inserts + saves to disk.
- **`src/agnos_line.cyr` — ed/ex-style line editor** for agnos, reachable via
  `cyim --line <file>` (and the fallback when the framebuffer console isn't up).
  Reads whole lines off the cooked console; commands: `p`/`N`/`A,Bp`/`%p`,
  `a`/`i`/`c`/`d`, `s/old/new/`, `w`/`wq`/`q`/`q!`, `=`, `h`. Reuses the gap buffer.

### Fixed

- **Entry point double-ran on agnos.** The module-scope `var exit_code = main();`
  made `main` a gvar-initializer that ran before cyrius's init-rsp capture (empty
  `argv`) AND a second time at the real entry; literal `syscall(60, …)` is
  `winsize` on agnos, not exit. Switched to the bare-call `_agnos_entry()` pattern
  (kii/agnsh/owl), correct on both targets (`SYS_EXIT` = 60 Linux / 0 agnos).
- **`--agnos` build failed on 6 reachable-undef functions.** `sys_fork`/
  `sys_execve`/`sys_dup2` (LSP subprocess spawn in the `cyim-lsp` bundle) are
  gated Linux-only by wrapping `cyim_lsp_init`'s registrations in
  `#ifndef CYRIUS_TARGET_AGNOS` (address-taken handlers stay reachability roots
  even in an uncalled fn — gating the call alone is not enough), so LSP is a
  Linux-only feature and the spawn chain is unreachable on agnos. `tty_probe`
  gained an agnos peer.

### Changed

- **darshana `0.8.0` → `0.8.2`** for the agnos `tty_raw`/`tty_cooked`/`tty_isatty`
  peers (agnos has no `ioctl` termios; the peers are no-op/console-grid based).

## [1.7.5] — 2026-06-22

### Changed

- **cyrius toolchain pin `6.2.11` → `6.2.36`** — aligns with the latest cyrius (closes the
  6.2.11→6.2.36 gap; 6.2.31–6.2.36 agnos-stdlib fixes). Host + `--agnos` builds re-verified
  clean. No source change.

## [1.7.4] — 2026-06-22

**Patch — darshana `0.7.0` → `0.8.0` dependency refresh.**

darshana 0.8.0 adds an agnos `tty_winsize` branch (backed by the kernel `winsize`#60
syscall, agnos 1.45.13). Additive only: cyim vendors the `tty_winsize` symbol but does
not yet call it (resize-aware editor rendering remains a future feature), so this brings
the symbol's agnos variant in with no cyim behavior change. The pre-0.8.0 darshana
breaking changes were already absorbed at cyim's 0.7.0 pin, so this is a clean additive
bump.

## [1.7.3] — 2026-06-15

**Patch — cyrius `6.2.7` → `6.2.11` toolchain pin bump + vendored-stdlib
re-sync.**

Pure pin move. Unlike 1.7.2 (which ported a darshana breaking rename),
this cut has **no cyim-side callsite changes** — the editor source is
byte-for-byte unchanged. The vendored stdlib in `lib/` was re-synced to
the 6.2.11 snapshot via `cyrius lib sync`; the delta is confined to 8
modules cyim does not link (`net`, `tls*`, `sandhi`, `mabda`), so the
DCE binary is **byte-identical to 1.7.2 at 1,226,704 B**. No dep version
moved (darshana 0.7.0 / vyakarana 2.2.3 hold).

### Changed
- `cyrius.cyml [package].cyrius`: `6.2.7` → `6.2.11`.
- `lib/` re-synced to the 6.2.11 stdlib snapshot (8 unlinked modules
  updated; no modules added or dropped).

### Build
- DCE binary: **1,226,704 B** — 0 B delta vs 1.7.2 (changed stdlib
  modules are outside cyim's link graph).

### Tests
- `cyrius test` 22 suites / 1150 assertions PASS, `cyrius fuzz` 3/3
  PASS, `cyrius lint` 0 warnings, `cyrfmt --check` clean.

## [1.7.2] — 2026-06-15

**Patch — cyrius 6.2.7 toolchain bump + dep refresh + vendored-stdlib
re-sync.**

Unlike 1.7.1 (a no-op forward-compat refresh), this cut lands real
cyim-side callsite changes: darshana 0.7.0 renamed two of the
symbols cyim actually calls, and the vendored stdlib in `lib/` is
re-synced to the 6.2.7 snapshot — the pin moved at 1.7.1 but the
vendored stdlib was never advanced off the 6.0.1-era files, so every
build was compiling the 6.2.7 cycc against stale 6.0.1 stdlib source
(`note: cwd ./lib/ shadows version-pinned …` on every invocation).

### Changed

- **`cyrius.cyml`** — `[package].cyrius` `6.0.1` → `6.2.7`.
- **`cyrius.cyml`** — `[deps.darshana].tag` `0.4.0` → `0.7.0`.
  0.7.0 is the first darshana cut to **break** the API for symbols
  cyim consumes (see Fixed). Comment block updated to record the
  rename and the new pin.
- **`cyrius.cyml`** — `[deps.vyakarana].tag` `2.2.1` → `2.2.3`.
  Tokenizer/grammar refresh; no cyim callsite change (the 45-grammar
  routing in `src/lang.cyr` is unaffected).
- **`cyim-lsp`** — pin stays `1.5.0` (already latest); the bundle is
  self-contained and rebuilds clean against 6.2.7.
- **`lib/` (vendored stdlib)** — re-synced to the 6.2.7 snapshot via
  `cyrius lib sync` (97 files), then the 11 modules 6.2.7 dropped
  from stdlib (`audio`, `base64`, `bigint`, `csv`, `cyml`, `json`,
  `linalg`, `matrix`, `toml`, `u128`, `vidya`) were removed so `lib/`
  is now an exact 6.2.7 mirror + the three resolved dep distfiles.
  Silences the shadow-lib drift note on every build.
- **`src/cli.cyr`, `src/window.cyr`** — reformatted to 6.2.7
  `cyrfmt`'s revised continuation-line indent rule (paren-alignment →
  fixed indent). Whitespace-only, token-identical, idempotent; no
  behavior change. Restores `cyrfmt --check` clean under the new pin.
- **`cyrius.lock`** — auto-refreshed by `cyrius deps` (107 entries).

### Fixed

- **darshana 0.7.0 API drift** — three callsites ported:
  - `tty_itoa(buf, pos, n)` → `tty_dec_buf(buf, pos, n)`; the return
    changed from digit-count to the new write position.
    `src/render.cyr`'s `_render_leaf_status` recovers the digit count
    with `… - pos` (at `pos == 0` in the test the two coincide).
  - `tty_cooked(0)` → `tty_cooked()` — the no-longer-needed arg was
    dropped (`src/main.cyr`, `src/tty.cyr`).
  - `tty_apply_raw_flags` → `_tty_apply_raw_flags` — darshana
    privatized it; the white-box `tests/tty.tcyr` group still reaches
    it by name (same compilation unit) but is now redundant with
    darshana's own suite and flagged for a future drop.
- **Stale stdlib include in `tests/smcyr/lsp_fold.smcyr`** — dropped
  the vestigial `include "lib/json.cyr"` (left over from the
  cyim-lsp 1.0.2 era). The 1.5.0 bundle references no `json_*`
  symbol — `lsp_content_to_json_string` is its own — so the include
  only survived because the 6.0.1 `lib/json.cyr` happened to be
  vendored. With `json` dropped from 6.2.7 stdlib the include broke
  the smoke; removing it restores the 13-assertion PASS.

### Verification

- `cyrius test` — 22 suites, **1150 assertions** PASS, 0 failures.
- `cyrius fuzz` — 3 harnesses PASS (driver 5000 keystrokes, tokenizer
  100×1KB, buffer 10000 ops).
- `tests/cli_smoke.sh` — 118 PASS; `tests/integration_smoke.py` — all
  PASS; `tests/smcyr/lsp_fold.smcyr` — 13 PASS.
- `cyrius lint` — 0 warnings; `cyrfmt --check` — clean.

### Binary

- **`build/cyim`** (CYRIUS_DCE=1): **1,226,704 B** — +12,048 B over
  1.7.1's 1,214,656 B (6.2.7 codegen + the darshana 0.7.0 / vyakarana
  2.2.3 surface).

## [1.7.1] — 2026-05-20

**Patch — darshana 0.4.0 + cyrius 6.0.1 dep refresh.**

Forward-compat dep bump closing darshana's M3 milestone (cyim
integration). cyim has been the live darshana consumer since 1.7.0
picked up darshana 0.2.0; 1.7.1 advances to darshana 0.4.0 and the
ecosystem-wide cyrius 6.0.1 pin. **No behavior change** at the cyim
surface — `src/tty.cyr` stays the 37-line `tty_probe`-only shim,
`src/main.cyr` is untouched, no callsite of darshana's expanded API
landed in cyim this cut.

The darshana 0.4.0 surface adds primitives cyim does not yet call
but is now forward-compat to use without another dep bump:

- `tty_winsize(fd, &rows, &cols)` — TIOCGWINSZ ioctl for dynamic
  resize support (darshana v0.3.0).
- `tty_open_signalfd(mask)` + `TTY_SIGMASK_EXIT`/`TTY_SIGMASK_WINCH`
  — signalfd-routed HUP/INT/TERM cleanup and SIGWINCH resize, no
  rt_sigaction sa_restorer trampoline trap (v0.3.0).
- `tty_clear_to_eol()` / `tty_clear_to_end()` — partial-clear
  helpers for region-repaint loops (v0.3.0).
- `tty_sgr(code)` + `tty_sgr_reset()` + 16 `TTY_FG_*` foreground
  color constants (v0.3.5), with `tty_sgr` now rejecting codes
  outside `[0, 999]` before any write reaches fd 1 (v0.4.0).

Also new at darshana 0.4.0: ADR 0002 codifies the "darshana provides
primitives; consumers own teardown" posture — cyim's existing exit
wiring already conforms (`tty_cooked` is idempotent and reaches the
module-global saved state from any handler), so this is
informational for cyim, not actionable.

### Changed

- **`cyrius.cyml`** — `[package].cyrius` `5.10.20` → `6.0.1`
  (ecosystem-wide cycc bump that landed at darshana v0.3.5 and
  bannermanor M5). cyim-lsp's own pin will move in lockstep at its
  next cut; cyim's `[deps.cyim-lsp].tag` stays at 1.5.0 — same
  pattern as 1.7.0's lockstep handling with the 5.10.10 → 5.10.20
  window.
- **`cyrius.cyml`** — `[deps.darshana].tag` `0.2.0` → `0.4.0`.
  Comment block expanded to record the bumped surface and the
  rationale (forward-compat refresh, no cyim callsites yet).
- **`cyrius.lock`** — auto-refreshed by `cyrius deps`.

### Unchanged (deliberately)

- `src/tty.cyr` — still the cyim-internal `tty_probe()` and the
  `#ifdef CYRIUS_TARGET_LINUX` guard. No callsite ports to the new
  darshana surface in this cut.
- `src/main.cyr` — include chain identical to 1.7.0.
- Every other cyim source file — no functional edits.

### Stdlib drift inherited (informational)

The 5.10.20 → 6.0.1 cyrius window crosses a major cycc release.
cyim's local `lib/` carries in-progress type-annotation refresh
edits (`lib/io.cyr`, `lib/regex.cyr`, `lib/string.cyr`) that align
with 6.0.1's stricter signature surface (`path: cstring`, `: i64`
return annotations). The shadow-lib note from `cyrius build` is
expected and benign while those edits are in flight; the
version-pinned snapshot at `~/.cyrius/versions/6.0.1/lib/` is the
upstream reference.

### Verification

- `cyrius build src/main.cyr build/cyim` — OK on the bumped manifest.
- `cyrius test src/test.cyr` — exit 0.
- Local-cached darshana 0.4.0 (seeded from the live darshana
  working tree) — drops in cleanly; `lib/darshana.cyr` materialized
  as a regular file (was a symlink on the 5.10.20 cache; cosmetic
  shift introduced by the 6.0.1 cycc cache layout).

## [1.7.0] — 2026-05-09

**Minor — toolchain refresh + darshana TUI dep pickup.**

First minor of the post-1.6.x cycle. Pure infrastructure cut as
the user FYI'd at 1.6.5: cyrius toolchain pin 5.10.10 → 5.10.20,
new `[deps.darshana]` block consuming the TUI library that was
extracted from cyim's own `src/tty.cyr` donor source. Cyim is the
primary donor and first consumer (per the saved
project-darshana memory).

cyim-lsp's `[package].cyrius` moves in lockstep (5.10.10 →
5.10.20) but stays at tag 1.5.0 — same pattern as 1.6.1's
in-tree edit before the 1.6.3 tag publish.

The remarkable result of the donor relationship: **binary
byte-identical to 1.6.8 modulo `_VERSION_STR_CYIM` regen.**
cyim's `src/tty.cyr` shed ~140 lines (the donor surface) but
darshana's bundle restored the same symbols byte-for-byte;
DCE coalesces to the same output. cyim 1.7.0 has fewer
direct source lines and a cleaner separation of concerns,
without paying any binary cost.

### Added

- **`[deps.darshana]` in `cyrius.cyml`** — pinned at tag
  `0.2.0`. Distfile `dist/darshana.cyr`; consumer-side
  `include "lib/darshana.cyr"` in `src/main.cyr` brings the
  module bodies into cyim's compilation unit at fold-in time.
  Darshana exports the TTY/raw-mode primitives (termios bit
  twiddling + `tty_raw` / `tty_cooked` + ANSI helpers +
  `tty_move` / `tty_itoa`) — three `[lib]` modules: `termios`,
  `ansi`, `cursor`.

### Changed

- **`cyrius.cyml`** — `[package].cyrius = "5.10.20"` (was
  `"5.10.10"`). Local toolchain conformed via `cyriusly use 5.10.20`
  per the pin-authority rule. cyim-lsp's own pin moves in
  lockstep (`cyim-lsp/cyrius.cyml [package].cyrius` 5.10.10 →
  5.10.20; no tag bump, mirrors 1.6.1's in-tree edit pattern).
  `[deps.cyim-lsp].tag` stays at 1.5.0; a future cyim-lsp tag
  cut publishes the new pin (cyim picks up later).
- **`src/main.cyr`** — adds `include "lib/darshana.cyr"` after
  `lib/cyim-lsp.cyr` and before `src/plugin.cyr`. Single-pass
  resolution: must come before `src/tty.cyr` (line 73) because
  cyim's `tty_probe()` calls `tty_raw` / `tty_cooked` from
  darshana.
- **`src/tty.cyr`** — stripped down to the cyim-internal raw-
  mode smoke (`tty_probe()` only, plus its `#ifdef CYRIUS_TARGET_LINUX`
  guard). Removed: termios bit constants (`TIO_*`, `SYS_IOCTL`,
  `TCGETS`, `TCSETS`), saved-state globals (`_tty_saved`,
  `_tty_in_raw`), termios load/store helpers (`tio_load32`,
  `tio_store32`), the `tty_apply_raw_flags` / `tty_raw` /
  `tty_cooked` triple, ANSI helpers (`tty_alt_*`, `tty_clear`,
  `tty_cursor_*`), and cursor positioning (`tty_itoa`,
  `tty_move`). All of those now resolve through darshana's
  bundle. **File shrinks 207 → ~37 lines** (~82% reduction);
  the donor relationship is now visibly clean.

### Stdlib drift inherited (informational)

The 5.10.10 → 5.10.20 cyrius window includes 10 patch releases
of stdlib drift that cyim (and cyim-lsp via its own pin) inherit
via `cyrius deps`. Spot-checked (functionally equivalent):
- `lib/io.cyr` — read/write helpers expanded.
- `lib/syscalls_*` — additional syscall coverage.
- `lib/result.cyr`, `lib/str.cyr`, `lib/string.cyr`,
  `lib/vec.cyr` — minor refinements.

None of these affect cyim's runtime behaviour at the surface
level — gates verify identical output across both versions.

### Performance

Bench numbers vs 1.6.8 baseline (closeout audit) — all within
sampling noise:

| Bench | 1.6.8 | 1.7.0 | Δ |
|-------|------:|------:|--:|
| `buf_fill_1MB` | 13.5 ms | 13.3 ms | -1% |
| `buf_fill_10MB` | 140 ms | 144 ms | +3% |
| `buf_move_10K_cycles_10MB` | 49 ms | 47 ms | -3% |
| `render_build_line_80c_x1000` | 265 µs | 274 µs | +3% |
| `highlight_buf_1MB_cyrius` | 307 ms | 311 ms | +1% |
| `highlight_buf_cache_hit_x1000` | 17 µs | 17 µs | 0 |

All deltas within the noise floor of the bench harness. The
toolchain bump didn't introduce regressions on cyim's hot or
cold paths.

### Binary

- `build/cyim` (CYRIUS_DCE=1): **1,214,656 B** —
  **byte-identical to 1.6.8** modulo the regenerated
  `_VERSION_STR_CYIM` literal (`"cyim 1.6.8\n"` →
  `"cyim 1.7.0\n"`, same byte length). The donor-surface shift
  from `src/tty.cyr` to darshana's `[lib]` modules is
  byte-equivalent at the DCE-stripped output: bodies were
  byte-identical, the same set of symbols is reached, and DCE
  coalesces to the same image.

### Status

- **Plugin ABI freeze (1.3.6 / ADR 0004) holds.** No plugin
  ABI changes; this cut doesn't touch the dispatch table, hooks,
  or plugin-facing surface.
- **Darshana is the second external Cyrius dep cyim consumes
  via the sandhi pattern** (after vyakarana M2 and cyim-lsp
  1.4.0). Same shape — `[deps.<name>]` block, `[lib]` modules
  bundled into one distfile, consumer-side `include` in
  `src/main.cyr`.
- **Bundle self-containment verified**: darshana's distfile
  resolves cleanly under cyim's `[deps.stdlib]` (the surface
  it needs — `syscalls`, `alloc`, `io`, `assert` — is a strict
  subset of cyim's already-pulled list).
- **No new cyim ABI surface.** The `tty_*` symbols cyim's
  callers (mostly `src/render.cyr` + `src/driver.cyr`) consume
  are unchanged in name and behaviour; only the definition site
  moved.

### Verification

- `cyriusly use 5.10.20` — local toolchain conformed.
- `cyrius deps` — **3 deps resolved** (vyakarana 2.2.1,
  cyim-lsp 1.5.0, darshana 0.2.0). Lock updated.
- `cyrius test` — **22 suites, 1150 assertions PASS**, 0 fail
  (unchanged vs 1.6.8 — TTY surface exercised at runtime via
  integration smoke).
- `cyrius fuzz` — 3 PASS.
- `cyrius lint` — 24 src files, 0 warnings each.
- `cyrfmt --check` — 24 files clean.
- `tests/cli_smoke.sh` — 118 PASS.
- `tests/integration_smoke.py` — all PASS.
- `cyrius smoke tests/smcyr/lsp_fold.smcyr` — 1 PASS.
- `CYRIUS_DCE=1 cyrius build` — clean.
- `cyrius bench` — see Performance above.

### Carry-forward

- **cyim-lsp tag publish** — like 1.6.3's relationship to
  1.6.1's in-tree pin edit, cyim-lsp will eventually cut a tag
  publishing the 5.10.20 pin (likely 1.6.0 or 1.5.1; user's
  call). cyim picks it up via a future `[deps.cyim-lsp].tag`
  bump.
- **darshana surface growth** — cyim's `src/render.cyr` does
  more ANSI emission than darshana 0.2.0 currently exposes;
  if the render path's escape sequences keep growing, future
  refactors could push more into darshana. Wait-for-third-
  instance applies before any extraction.

## [1.6.8] — 2026-05-09

**Closeout cut for the 1.6.x cycle.** Pure verification per
CLAUDE.md "Closeout Pass" policy ("Run a closeout pass before
tagging X.Y.0 or X.0.0. Ship as the last patch of the current
minor"). All 11 audit steps PASS; **0 CRITICAL / 0 HIGH /
0 MEDIUM / 0 LOW** new findings. Binary byte-identical to
1.6.7 modulo `_VERSION_STR_CYIM` regen.

The 1.6.x catch-up cycle ran 7 cuts deep (1.6.1 toolchain →
1.6.7 final consumer activation), absorbing infrastructure
drift accumulated across 1.4.x and 1.5.x feature work and
closing every deferred-polish item that 1.5.2's audit triaged.

Audit doc: [`docs/audit/2026-05-09-1.6x-closeout.md`](docs/audit/2026-05-09-1.6x-closeout.md).

### Closeout findings

**Carry-over from 1.5.2:**
- **F-CO-2** (informational — "load uri + jump to lc" pattern at
  2 instances): unchanged at 1.6.8. cyim-lsp 1.4.0 / 1.5.0 didn't
  add a third LSP-jump-via-uri call site. Stays informational.

**New in 1.6.x:** none.

### Audit highlights

- **Test surface 973 → 1150 assertions** (+177 across the cycle):
  marks (+50), lang catch-up + basename (+79), plugin
  split-ABI + arrow-keys (+37), plus +11 elsewhere.
- **Cyim-side dead-code floor 24 → 22** (net -2): no removal
  pass; both deltas absorbed naturally.
- **Cold-tokenize regression 253 ms → 307 ms (+21%)** —
  vyakarana 2.0.0 streaming-API alloc overhead, documented at
  1.6.1 and accepted. One-shot per file open, not on the
  interactive flow. Cache-hit (hot path) within sampling noise.
- **Wait-for-third-instance:** all watch-list items at
  instance 1 or 2; nothing crossed the threshold. No refactor
  extracted.
- **Security re-scan:** 0 new findings. No `sys_system` /
  `exec_vec` additions; one new `var buf[N]` declaration
  (`nbuf[64]` in `_lang_path_has_any_basename`) is bounds-clamped
  inline-list-token destination — no untrusted input reaches it.
- **Downstream check:** agnoshi / aethersafha do not yet
  reference cyim — informational only at this stage.
- **Version sync:** `VERSION` / `cyrius.cyml` / `version_str.cyr`
  / CHANGELOG header / intended git tag all match `1.6.8`.

### Binary

- `build/cyim` (CYRIUS_DCE=1): **1,214,656 B** —
  byte-identical to 1.6.7 modulo the regenerated
  `_VERSION_STR_CYIM` literal (`"cyim 1.6.7\n"` →
  `"cyim 1.6.8\n"`, same byte length, byte-equivalent diff).

### Verification

- `cyrius test` — **22 suites, 1150 assertions PASS** (no
  test additions; closeout is verification).
- `cyrius fuzz` — 3 PASS.
- `cyrius lint` — 24 src files, 0 warnings each.
- `cyrfmt --check` — 24 files clean.
- `tests/cli_smoke.sh` — 118 PASS.
- `tests/integration_smoke.py` — all PASS.
- `cyrius smoke tests/smcyr/lsp_fold.smcyr` — 1 PASS.
- `rm -rf build && cyrius deps && CYRIUS_DCE=1 cyrius build` — clean.

### Carry-forward to v1.7.0

The 1.6.8 bench numbers become the v1.7.0 baseline. v1.7.0 is
anticipated to be a mechanical refresh: cyrius toolchain 5.10.10
→ 5.10.20 + new `[deps.darshana]` block (TUI lib being extracted
from cyim's `src/tty.cyr` + `src/render.cyr`). Cut as a minor
per the toolchain-bump-as-minor convention vyakarana 2.2.0 set.

**The 1.6.x cycle is closed.** The next cycle opens demand-gated;
the catch-up channel work converges here.

## [1.6.7] — 2026-05-09

**cyim-lsp 1.5.0 pickup — open-in-split for `:lsp-find-refs`,
plus arrow keys in list mode.**

Seventh bite of the 1.6.x catch-up cycle. Lands two carry-over
items at once because 1.6.7 hadn't been tagged yet when the
arrow-keys piece was scoped — bundling fits the same release
window:

1. **Open-in-split** — cyim-lsp 1.5.0's example-glue refactor
   activates cyim 1.6.6's `plugin_buf_load_file_split` ABI
   through two new ex-commands (`:lsp-find-refs-split` /
   `:lsp-find-refs-vsplit`).
2. **Arrow keys in list mode** — `editor_feed`'s CSI parser
   now routes `ESC [ A` / `ESC [ B` (Up / Down) to
   `_plugin_list_prev` / `_plugin_list_next` when
   `_plugin_list_active == 1`. Mirror of mode.cyr's existing
   j/k routing; closes the last 1.5.x deferred-polish carry-over.

cyim-lsp 1.5.0's `[lib]` source was unchanged (banner-only
distfile delta vs 1.4.0); the work is entirely in the example
glue and cyim's `src/plugins/lsp_glue.cyr` mirror.

User-visible: `:lsp-find-refs` (unchanged — replaces current
pane), `:lsp-find-refs-split` (new — splits horizontal, new pane
below, focus moves there), `:lsp-find-refs-vsplit` (new — splits
vertical, new pane right). Default in-place behaviour preserved
byte-for-byte; users on cyim < 1.6.6 with cyim-lsp 1.4.0 glue
continue to work without change.

### Changed

- **`cyrius.cyml`** — `[deps.cyim-lsp].tag = "1.5.0"` (was
  `"1.4.0"`). `cyrius deps` re-resolved; `lib/cyim-lsp.cyr`
  symlink now points at `~/.cyrius/deps/cyim-lsp/1.5.0/dist/cyim-lsp.cyr`
  (2425 lines, byte-identical to 1.4.0 modulo banner — `[lib]`
  unchanged).
- **`cyrius.lock`** — cyim-lsp sha updated; vyakarana sha
  unchanged.
- **`src/plugins/lsp_glue.cyr`** — mirror of cyim-lsp 1.5.0's
  example-glue refactor:
  - New module-level `_cyim_lsp_ref_split_mode` (i64; default
    0). Set by the entering ex-command, read by
    `_cyim_lsp_on_ref_select` at jump time.
  - Existing `_cyim_lsp_ex_find_refs` body extracted into
    `_cyim_lsp_ex_find_refs_with_mode(s, mode)` shared helper.
  - `_cyim_lsp_ex_find_refs(s)` thinned to a single line (sets
    mode 0 via the helper).
  - New `_cyim_lsp_ex_find_refs_split(s)` (mode 1) and
    `_cyim_lsp_ex_find_refs_vsplit(s)` (mode 2).
  - `_cyim_lsp_on_ref_select` branches: mode 0 →
    `plugin_buf_load_file`, mode 1/2 →
    `plugin_buf_load_file_split(..., SPLIT_HORIZONTAL/SPLIT_VERTICAL)`.
  - `cyim_lsp_init` registers the two new ex-commands
    (`:lsp-find-refs-split`, `:lsp-find-refs-vsplit`) alongside
    the existing four.

### Added — arrow keys in list mode

- **`src/driver.cyr` `editor_feed`** — when
  `_plugin_list_active == 1`, the CSI dispatch routes `ESC [ A`
  (Up) to `_plugin_list_prev` and `ESC [ B` (Down) to
  `_plugin_list_next`. Left / Right finals (`C` / `D`) are
  swallowed (consumed without effect) since a single-column
  picker has no horizontal navigation. Outside list mode the
  existing `motion_apply(ACT_MOVE_*)` routing is unchanged.
- **`tests/plugin.tcyr` extended 109 → 125 assertions** (+16
  across 5 new groups for the arrow-key surface):
  - Down advances index (and clamps at `count - 1`).
  - Up moves index back (and clamps at 0).
  - Left/Right swallowed (no list-index change, no buffer
    mutation).
  - After list dismiss, arrow keys resume motion routing
    (regression guard for the active-leaf case).
  - Lone ESC outside a CSI head still routes as a single byte
    (no 3-byte lookahead overrun — preserves
    INSERT-mode-exit semantics).

### Status

- **No new cyim ABI surface.** The `plugin_buf_load_file_split`
  ABI shipped in 1.6.6; this cut just consumes it. Plugin ABI
  freeze (1.3.6 / ADR 0004) holds.
- **Default behaviour preserved.** `:lsp-find-refs` (and `gr`
  via the prefix-keymap) continues to load in-place — the
  mode-0 branch is byte-equivalent to pre-1.6.7 logic.
- **Arrow-key surface is parity-only.** j/k continue to work
  unchanged in list mode (mode.cyr handles the byte-level
  dispatch); arrow keys now do the same via editor_feed. No
  user-visible regression for either input style.
- **Open-in-split is currently ex-command-only.** Keymap
  bindings for `:lsp-find-refs-split` / `:lsp-find-refs-vsplit`
  (e.g. `gR`, `gv`, etc.) are deferred — would land via either
  a `.cyimrc` keymap surface or a future cyim-lsp glue update.

### Binary

- `build/cyim` (CYRIUS_DCE=1): **1,214,656 B** (+776 over 1.6.6's
  1,213,880 B). Deltas:
  - cyim-lsp 1.5.0 pickup (~648 B): helper extraction net-zero
    + two thin-wrapper ex-commands ~160 B + on_select branch
    ~200 B + register calls ~150 B + `_cyim_lsp_ref_split_mode`
    module global ~16 B + scaffolding.
  - Arrow-key routing (~128 B): the `_plugin_list_active == 1`
    branch in `editor_feed`'s CSI dispatch + the two
    `_plugin_list_*` calls.

### Verification

- `cyrius deps` — re-resolved, lock updated.
- `cyrius test` — **22 suites, 1150 assertions PASS** (+16 vs
  1.6.6 — all in `tests/plugin.tcyr`'s new arrow-key groups;
  the cyim-lsp 1.5.0 pickup is exercised via the lsp smoke
  harness at runtime).
- `cyrius fuzz` — 3 PASS.
- `cyrius lint` — 24 src files, 0 warnings each.
- `cyrfmt --check` — 24 files clean.
- `tests/cli_smoke.sh` — 118 PASS.
- `tests/integration_smoke.py` — all PASS.
- `cyrius smoke tests/smcyr/lsp_fold.smcyr` — 1 PASS.
- `CYRIUS_DCE=1 cyrius build` — clean.

## [1.6.6] — 2026-05-09

**Plugin ABI: `plugin_buf_load_file_split(s, path, direction)`.**

Sixth bite of the 1.6.x catch-up cycle. Adds an additive plugin
ABI for opening a file in a new split window — the cyim side of
the "open-in-split" carry-over from 1.5.x deferred polish. Same
dedup + load-or-reuse semantics as `plugin_buf_load_file`, but
splits the active window first and moves focus to the new leaf.

Two new public constants pin the direction surface:
`SPLIT_HORIZONTAL = 0` (new pane below; matches `:sp`),
`SPLIT_VERTICAL = 1` (new pane right; matches `:vsp`). Unknown
values default to horizontal so a future `SPLIT_TAB` /
`SPLIT_FLOAT` etc. doesn't silently break this call site.

cyim-lsp follow-up at 1.5.0 will consume this — `_cyim_lsp_on_ref_select`
gains a "split" hint and routes through the new ABI when the
caller wants to keep the current buffer visible. That's a
separate cyim-lsp cut + cyim 1.6.x pickup.

**Additive ABI** per ADR 0004's freeze envelope: nothing
existing changed shape. `plugin_buf_load_file` stays unchanged;
the freeze guarantees consumers compiled against cyim 1.3.6+
continue to work without touching `lsp_glue.cyr` or any other
plugin source.

### Added

- **`plugin_buf_load_file_split(s, path, direction)` in
  `src/plugin.cyr`** (~85 lines). Public ABI that:
  1. Validates `path != 0`; sets `ERR_NO_FILE_NAME` on null.
  2. Initializes the buflist via `bl_init`.
  3. Resolves to a buflist index — dedups via `_cmd_find_path`
     when path is already loaded; loads from disk via
     `buf_new` + `buf_load_file` otherwise. Path-not-found,
     too-large, and read-error all set the appropriate
     `ERR_*` and return 0.
  4. Maps `direction` to window.cyr's internal split type
     (`WIN_SPLIT_H = 1` / `WIN_SPLIT_V = 2`). Literal integers
     used inline rather than the named constants because Cyrius
     is single-pass and `motion.tcyr` / `dispatch.tcyr` include
     `plugin.cyr` without `window.cyr` — referencing the named
     constants would break their compile. The mapping is
     asserted by the new tests in `plugin.tcyr` (which DOES
     include `window.cyr`).
  5. Calls `window_split_active(s, split_type)`. If the split
     fails (degenerate window state, no active leaf), falls
     back to the in-place load behaviour of
     `plugin_buf_load_file` — caller never gets a silent
     no-op.
  6. Walks the parent of the original active leaf to find the
     new sibling (always `child_b` of the freshly created
     split node), points its `buf_idx` at the loaded file,
     moves `editor_set_active_leaf` to it.
  7. Returns the buf ptr.
- **`SPLIT_HORIZONTAL = 0` / `SPLIT_VERTICAL = 1`** — public
  constants for the direction parameter. Documented at the
  ABI surface listing in plugin.cyr's header.
- **`tests/plugin.tcyr` extended 88 → 109 assertions** (+21
  across 7 new groups for the split ABI):
  - Constants (2 assertions): `SPLIT_HORIZONTAL == 0`,
    `SPLIT_VERTICAL == 1`.
  - Horizontal split (8 assertions): pre-state is single leaf,
    post-load buflist grows, active buffer == loaded buf, root
    becomes a split node, active leaf changed and is now a
    leaf whose parent is the split.
  - Vertical split (1 assertion): split type stored at
    `load64(root)` is `WIN_SPLIT_V` (2).
  - Unknown direction (1 assertion): defaults to
    `WIN_SPLIT_H` (1).
  - Dedup against existing buflist entry (3 assertions):
    second split-load reuses the buf; buflist count unchanged.
  - Missing file (3 assertions): returns 0, `ERR_FILE_NOT_FOUND`
    set, no split happened (root still single leaf).
  - NULL path (2 assertions): returns 0, `ERR_NO_FILE_NAME`
    set.
  - Variables namespaced as `sp_h` / `sp_v` / `sp_unk` /
    `sp_dd` / `sp_miss` to avoid collision with the existing
    `s7` / `s8` / etc. function-scoped declarations later in
    `plugin.tcyr`'s `plugin_list_display` group (Cyrius vars
    are function-scoped per CLAUDE.md).

### Changed

- **`src/plugin.cyr` ABI surface header** — added the new
  function and two constants to the comment listing of public
  surface.

### Binary

- `build/cyim` (CYRIUS_DCE=1): **1,213,880 B** (+1,024 over
  1.6.5's 1,212,856 B). Delta is the
  `plugin_buf_load_file_split` body (~700 B after DCE) +
  the two new public-constant globals (~24 B each) +
  scaffolding around the new dispatch path.

### Status

- **No cyim-lsp consumer yet.** cyim-lsp 1.5.0 (planned) will
  thread a "split" hint through `_cyim_lsp_on_ref_select` and
  route through this ABI for the open-in-split UX. Until then,
  the new ABI is dormant — exercised only by `tests/plugin.tcyr`,
  not by any user-facing keybinding.
- **Plugin ABI freeze (ADR 0004) holds.** This is purely
  additive: `plugin_buf_load_file` stays unchanged, and the
  new function + constants are net new symbols.

### Verification

- `cyrius test` — **22 suites, 1134 assertions PASS** (+21
  vs 1.6.5).
- `cyrius fuzz` — 3 PASS.
- `cyrius lint` — 24 src files (incl. plugins/lsp_glue.cyr),
  0 warnings each.
- `cyrfmt --check` — 24 files clean.
- `tests/cli_smoke.sh` — 118 PASS.
- `tests/integration_smoke.py` — all PASS.
- `cyrius smoke tests/smcyr/lsp_fold.smcyr` — 1 PASS.
- `CYRIUS_DCE=1 cyrius build` — clean.

## [1.6.5] — 2026-05-09

**cyim-lsp 1.4.0 pickup — reference previews in `:lsp-find-refs`.**
Fifth bite of the 1.6.x catch-up cycle. cyim-lsp 1.4.0 added
`lsp_ref_preview(uri, line, max_chars)` as its second real
`[lib]` source change of the 1.x line; cyim 1.6.5 picks it up
and updates `_cyim_lsp_label_for_ref` to append the preview
snippet after `filename:line:col`. Closes the long-standing
"reference previews" carry-over from cyim's 1.5.x deferred
polish list.

User-visible change: pressing `gr` over a Cyrius symbol now
shows each reference as `filename:line:col  source-snippet-here`
(leading whitespace stripped, capped at 80 bytes). Files >1 MiB
or out-of-range lines surface the bare `filename:line:col`
(graceful fallback identical to 1.6.4 output).

### Changed

- **`cyrius.cyml`** — `[deps.cyim-lsp].tag = "1.4.0"` (was
  `"1.3.0"`). `cyrius deps` re-resolved; `lib/cyim-lsp.cyr`
  symlink now points at `~/.cyrius/deps/cyim-lsp/1.4.0/dist/cyim-lsp.cyr`
  (2425 lines, was 2305 at 1.3.0).
- **`cyrius.lock`** — cyim-lsp sha updated; vyakarana sha
  unchanged.
- **`src/plugins/lsp_glue.cyr`** — `_cyim_lsp_label_for_ref(uri,
  line, char)` now calls `lsp_ref_preview(uri, line, 80)` and
  appends the result after the coordinates separated by two
  spaces. Header comment "cyim-lsp bundle helpers consumed"
  lists the new helper alongside `lsp_uri_decode`. Mirror of
  cyim-lsp 1.4.0's `docs/examples/cyim_glue.cyr` reference glue
  change. Falls through cleanly when `lsp_ref_preview` returns
  0: `pl > 0` guards both the separator and the copy loop, so
  the label is byte-identical to 1.6.4's output in the
  no-preview-available case.

### Status

- **No new cyim ABI surface.** `lsp_ref_preview` is a
  cyim-lsp `[lib]` symbol — cyim's plugin ABI freeze (1.3.6 /
  ADR 0004) holds.
- **Minimum cyrius-lsp behaviour unchanged.** The reference
  glue still works against any LSP server that responds to
  `textDocument/references`; the preview helper just reads
  the file directly off disk.

### Binary

- `build/cyim` (CYRIUS_DCE=1): **1,212,856 B** (+2,160 over
  1.6.4's 1,210,696 B). Delta is the `lsp_ref_preview` call
  site in `_cyim_lsp_label_for_ref` (~200 B), the appended
  preview-copy branch (~600 B), and the `lsp_ref_preview` body
  pulled in from cyim-lsp 1.4.0's expanded distfile (~1,360 B
  after DCE — the helper isn't large but its file_read_all
  callout pulls extra io.cyr surface that DCE retains).

### Performance

References-picker label format runs once per `gr` invocation —
not on the highlight hot path. The added file_read_all per
reference is bounded by 1 MiB and N references typical < 50,
so the cumulative read cost for a typical `gr` is < 50 MiB
in the worst case (cold disk reads) and effectively zero for
warm cache. No new bench numbers needed; existing benches
unaffected.

### Verification

- `cyrius deps` — re-resolved, lock updated.
- `cyrius test` — **22 suites, 1113 assertions PASS**, 0 fail
  (unchanged vs 1.6.4 — the label change is exercised through
  the lsp smoke harness at runtime, not via tcyr).
- `cyrius fuzz` — 3 PASS.
- `cyrius lint` — 23 src files + 1 plugin file (lsp_glue.cyr),
  0 warnings each.
- `cyrfmt --check` — 24 files clean.
- `tests/cli_smoke.sh` — 118 PASS.
- `tests/integration_smoke.py` — all PASS.
- `cyrius smoke tests/smcyr/lsp_fold.smcyr` — 1 PASS.
- `CYRIUS_DCE=1 cyrius build` — clean.

## [1.6.4] — 2026-05-09

**Basename-driven language detection.** Closes the dockerfile /
makefile gap that 1.6.2's `tests/lang.tcyr` pinned as
`-> "plain"`. vyakarana ships grammars for both, and for shell
rc dotfiles the `.sh` / `.bash` extension probe was never going
to catch (`.bashrc`, `.zshrc`, `.profile` aren't extension-
keyed). 1.6.4 adds a basename probe that runs *before* the
extension table.

### Added

- **`lang_basenames(i)` in `src/lang.cyr`** — parallel to
  `lang_exts(i)`, returns space-separated **case-sensitive**
  basenames per language. Populated for three indices:
  - shell (`.bashrc .bash_profile .bash_aliases .zshrc
    .zprofile .zshenv .profile`),
  - dockerfile (`Dockerfile dockerfile Containerfile
    containerfile`),
  - makefile (`Makefile makefile GNUmakefile` — GNU Make's
    documented lookup order).
- **`_lang_path_basename_eq(path, name)`** — case-sensitive
  equality with directory-boundary check. Char before the
  basename must be `/` (47) or path-start; `foo.Dockerfile` and
  `xMakefile` are correctly rejected.
- **`_lang_path_has_any_basename(path, list)`** — walks the
  space-separated list inline, mirrors
  `_lang_path_has_any_ext`'s no-allocation shape (64 B local
  buffer is enough for any sane basename).
- **`detect_language_from_path` runs basename probe first**,
  extension probe second. Ordering matters: a literal
  `Dockerfile` shouldn't fall through to `.dockerfile`-as-
  extension (which would case-fold to "dockerfile" and mismatch
  every grammar's extension list anyway).
- **`tests/lang.tcyr` extended 77 → 103 assertions** (+26 net):
  4 new test groups for 1.6.4 — basename routing (11
  assertions), directory-prefix paths (5), boundary correctness
  (5: `foo.Dockerfile`, `xMakefile`, `notbashrc`, `MAKEFILE`,
  `DOCKERFILE` — all "plain"), probe ordering (2:
  `Dockerfile.txt -> plain`, `Dockerfile.json -> json`). The
  pre-1.6.4 dockerfile / makefile fall-through assertions
  flipped from `-> "plain"` to their proper grammar names; two
  remaining assertions confirm the shell rc dotfiles excluded
  from the basename list (`.bash_logout`, `.zlogin`) still fall
  to "plain", as a defensive regression-guard against future
  list growth.

### Changed

- **`src/lang.cyr` header comment** rewritten to document the
  dual-probe shape: basename probe (case-sensitive,
  directory-boundary checked) runs first; extension probe
  (case-insensitive suffix) second. Examples updated to include
  `Dockerfile` and `subdir/.bashrc`.

### Conventions encoded (1.6.4)

- **Case sensitivity is the basename probe's contract.** GNU
  Make's lookup order distinguishes `Makefile` from `makefile`
  from `GNUmakefile`; Docker's spec is case-sensitive on
  `Dockerfile`. Encoding all canonical capitalizations
  explicitly is more honest than case-folding.
- **Excluded by design** (rarely customized; line-length cap on
  `lang_basenames`): `.bash_logout`, `.zlogin`, `.zlogout`. Add
  back if a user asks.
- **`Justfile` / `Containerfile`** — `Containerfile` is in (it's
  Docker's Podman alias). `Justfile` isn't — vyakarana doesn't
  ship a grammar for it, so there's no destination to route to.

### Binary

- `build/cyim` (CYRIUS_DCE=1): **1,210,696 B** (+1,800 over
  1.6.3's 1,208,896 B). Delta is `lang_basenames` if-chain
  (~600 B), `_lang_path_basename_eq` (~500 B),
  `_lang_path_has_any_basename` (~700 B). The basename probe
  added one extra walk per `detect_language_from_path` call,
  but that's one-shot per file open — not on the highlight hot
  path.

### Verification

- `cyrius test` — **22 suites, 1113 assertions PASS** (+26 over
  1.6.3 — net of +27 added in lang.tcyr minus -1 from the
  dropped fall-through verification group's reorganization).
- `cyrius fuzz` — 3 PASS.
- `cyrius lint` — 23 src files, 0 warnings each.
- `cyrfmt --check` — 23 files clean.
- `tests/cli_smoke.sh` — 118 PASS.
- `tests/integration_smoke.py` — all PASS.
- `cyrius smoke tests/smcyr/lsp_fold.smcyr` — 1 PASS.
- `CYRIUS_DCE=1 cyrius build` — clean.

## [1.6.3] — 2026-05-09

**cyim-lsp 1.3.0 pickup.** Third bite of the 1.6.x catch-up
channel. cyim-lsp 1.3.0 is the toolchain-bump tag that publishes
the `cyrius.cyml [package].cyrius = 5.10.10` edit cyim 1.6.1
made in-tree. Pure infrastructure cut on the cyim-lsp side — no
`[lib]` source change, no example-glue change, no behaviour
delta. cyim's pickup is correspondingly minimal: one tag bump in
`cyrius.cyml`, one `cyrius deps`, gates re-verified.

The cyim-lsp distfile resolved at the new tag is byte-identical
to 1.2.1 modulo the version banner (2305 lines unchanged), so
cyim's binary is byte-identical to 1.6.2's: **1,208,896 B**.

### Changed

- **`cyrius.cyml`** — `[deps.cyim-lsp].tag = "1.3.0"` (was
  `"1.2.1"`). `cyrius deps` re-resolved; `lib/cyim-lsp.cyr`
  symlink now points at `~/.cyrius/deps/cyim-lsp/1.3.0/dist/cyim-lsp.cyr`.
- **`cyrius.lock`** — cyim-lsp sha updated; vyakarana sha
  unchanged.

### Status

- **No cyim source changes.** This is a banner-only consumer
  pickup. `src/plugins/lsp_glue.cyr`, all `[lib]` symbols, and
  every test stay byte-identical to 1.6.2.
- **ABI freeze** (1.3.6 / ADR 0004) holds. cyim-lsp 1.3.0 didn't
  touch the bundle; the freeze envelope wasn't tested by this
  cut.

### Binary

- `build/cyim` (CYRIUS_DCE=1): **1,208,896 B** (byte-identical
  to 1.6.2 — the cyim-lsp distfile didn't change shape, only the
  banner string). Recorded for the audit trail; no delta to
  explain.

### Verification

- `cyrius deps` — re-resolved, lock updated.
- `cyrius test` — **22 suites, 1087 assertions PASS**, 0 failures
  (unchanged from 1.6.2).
- `cyrius fuzz` — 3 PASS.
- `cyrius lint` — 23 src files, 0 warnings each (per-file iteration).
- `cyrfmt --check` — 23 files clean.
- `tests/cli_smoke.sh` — 118 PASS.
- `tests/integration_smoke.py` — all PASS.
- `cyrius smoke tests/smcyr/lsp_fold.smcyr` — 1 PASS.
- `CYRIUS_DCE=1 cyrius build` — clean.

## [1.6.2] — 2026-05-09

**Grammar-routing catch-up — 11 → 45 languages.** Second bite of
the 1.6.x catch-up channel. 1.6.1 pulled in vyakarana 2.2.1's
distfile (with all 45 grammars compiled into the binary) but
cyim's `src/lang.cyr` extension table still routed only the
original 10 — leaving 35 grammars linked but unreachable from
`detect_language_from_path`. 1.6.2 wires them.

### Added

- **34 new language entries in `src/lang.cyr`**: `cyml` (dedicated
  grammar — moves from "toml" routing), `markdown`, `cpp`,
  `csharp`, `css`, `scss`, `html`, `xml`, `go`, `java`, `kotlin`,
  `swift`, `ruby`, `php`, `lua`, `haskell`, `ocaml`, `elixir`,
  `crystal`, `julia`, `zig`, `nix`, `vue`, `svelte`, `powershell`,
  `sql`, `ini`, `graphql`, `protobuf`, `terraform`, `asm_x86_64`,
  `llvm_ir`, `dockerfile`, `makefile`. `LANG_COUNT` 11 → 45.
  Indices 0..10 preserved unchanged so `lang_index("...")` callers
  see the same numeric slots they did at 1.6.0.
- **34 grammar `.cyml` files in `grammars/`** — copied from
  vyakarana 2.2.1's repo so `highlight_init`'s binary-relative
  `grammars/` resolution finds the definitions at runtime. cyim's
  `grammars/` count 11 → 45.
- **`tests/lang.tcyr` extended 37 → 77 assertions** across two new
  groups: "1.6.2 grammar catch-up" (33 cases — one per new
  extension or extension family) and "dockerfile/makefile fall
  through" (2 cases — pinning the current "no basename detection"
  behavior so a future bite can flip the assertions when basename
  routing lands).

### Changed

- **`.cyml` routing moves from `toml` to dedicated `cyml` grammar.**
  The 1.6.0-era comment in `lang.cyr` flagged this as "an M2-future
  bite" because vyakarana didn't ship a CYML grammar yet. vyakarana
  2.2.1 does, so the routing tracks the dedicated grammar.
  `tests/lang.tcyr:22` updated: `.cyml -> cyml` (was `.cyml -> toml`).
- **`lang.cyr` header comments** rewritten to document the 1.6.2
  conflict-resolution decisions (`.cyml` move, `.s/.S/.asm`
  defaulting to `asm_x86_64`, dockerfile/makefile basename gap).
  Includes a "refactor when 46+" note: at 45 entries the if-chain
  pattern is the practical limit; future growth earns a parallel-
  global-array refactor or a vyakarana-metadata query, ADR'd
  before going.
- **`src/cli.cyr:529`** — wrapped a 127-char line spotted during
  this pass's per-file lint sweep. Pre-existing warning unrelated
  to 1.6.2's scope, but cheap to clean while in the file's mental
  cache. (See "Fixed" — the 1.6.1 lint claim was inaccurate.)

### Fixed

- **1.6.1 lint-cleanliness claim was inaccurate.** That release's
  verification reported "0 warnings" from `cyrius lint src/*.cyr`,
  but cyrlint takes one file per invocation — the glob only
  surfaced the first expanded path's result. 1.6.2 verifies via
  per-file iteration: 23 files, 0 warnings each (after the
  `cli.cyr:529` wrap above).

### Conflict-resolution decisions

- `.cyml` → `cyml` (was `toml`; dedicated grammar wins).
- `.s` / `.asm` → `asm_x86_64` (primary dev arch default;
  aarch64 routing waits for content sniff or a `.cyimrc`
  filetype override, neither of which ships in 1.6.x).
- `.zsh` → `shell` grammar (vyakarana's grammar is
  `.sh`/`.bash`-only, but zsh shares enough syntax to highlight
  cleanly through it; cyim retains the `.zsh` extension routing
  it shipped at 1.6.0).
- `.cyr` / `.tcyr` / `.bcyr` / `.fcyr` → `cyrius` (vyakarana's
  grammar metadata only declares `.cyr`/`.cyml`; cyim's local
  routing covers test/bench/fuzz harness extensions).
- `Dockerfile` / `Makefile` → `plain` (no extension, basename
  detection unimplemented in 1.6.x).

### Binary

- `build/cyim` (CYRIUS_DCE=1): **1,208,896 B** (+4,960 over 1.6.1's
  1,203,936 B). Delta is the 34 new `lang_name`/`lang_exts`
  if-chain entries (~145 B per language pair after DCE). Notably
  *no* delta from the new grammar `.cyml` files — those are
  loaded at runtime, not compiled into the binary.

### Performance

Bench numbers within sampling noise of 1.6.1 — the extension table
is walked once per file open (worst case 45 string-suffix compares
on a path miss), not on the highlight hot path:

| Bench | 1.6.1 | 1.6.2 |
|-------|------:|------:|
| `highlight_buf_1MB_cyrius` | 318 ms | 312 ms |
| `highlight_buf_cache_hit_x1000` | 17.5 µs | 16 µs |
| `render_build_line_80c_x1000` | 270 µs | 294 µs |

### Deferred to later 1.6.x

- **Basename-driven detection** (`Dockerfile`, `Makefile`,
  `.bashrc`, `Justfile`, etc.) — adds a second probe path
  alongside extension matching. Small surface, but distinct
  enough to deserve its own bite.
- **Architecture refactor of `lang.cyr`** — at 45 entries the
  if-chain is at its practical limit. Further growth (or the
  basename surface above) earns a refactor; ADR before going.

### Verification

- `cyrius test` — **22 suites, 1087 assertions PASS** (+40 vs 1.6.1).
- `cyrius fuzz` — 3 PASS.
- `cyrius lint` — 23 files, 0 warnings (per-file iteration).
- `cyrfmt --check` — 23 files clean.
- `tests/cli_smoke.sh` — 118 PASS.
- `tests/integration_smoke.py` — all PASS.
- `cyrius smoke tests/smcyr/lsp_fold.smcyr` — 1 PASS.
- `CYRIUS_DCE=1 cyrius build` — clean.

## [1.6.1] — 2026-05-09

**Toolchain + vyakarana catch-up cut.** First step of the 1.6.x
catch-up channel: cyrius pin 5.9.16 → 5.10.10, vyakarana
1.0.2 → 2.2.1 (skipping every 1.x release in between — 14 minor
cuts). The only breaking surface across that vyakarana window is
the 2.0.0 `tokenize_source` removal, replaced by the streaming
primitive (`tokenize_stream_new` / `_feed` / `_finish` / `_free`).
cyim has a single call site (`src/highlight.cyr`); migration is
the documented 5-line dance plus a null-handle guard. cyim-lsp's
own toolchain pin moves in lockstep (5.9.16 → 5.10.10) but its
tag stays at 1.2.1; a 1.3.0 publish lands later in 1.6.x.

The 35 new vyakarana grammars (cpp, csharp, css, dockerfile,
elixir, go, graphql, haskell, html, ini, java, kotlin, lua,
makefile, markdown, ocaml, php, protobuf, ruby, scss, sql,
swift, xml, zig + powershell, crystal, julia, vue, svelte, nix,
terraform + asm_aarch64, asm_x86_64, llvm_ir, cyml) are linked
into the binary by the distfile but `src/lang.cyr`'s extension
table still routes only the original 10. Full extension-routing
catch-up is the 1.6.2 bite.

### Changed

- **`cyrius.cyml`** — `[package].cyrius` 5.9.16 → 5.10.10;
  `[deps.vyakarana].tag` 1.0.2 → 2.2.1. Local toolchain conformed
  via `cyriusly use 5.10.10` per the pin-authority rule.
- **`src/highlight.cyr`** — `tokenize_source(src, lang)` replaced
  by `tokenize_stream_new` + `_feed(s, src, strlen(src))` +
  `_finish(s, tb)` + `_free(s)`, with a `if (s == 0) { return 0; }`
  guard preserving 1.x's null-on-unregistered-grammar contract.
  Cache wiring at `buf_set_cache` unchanged. Header comments at
  `:9` and `:21` rewritten to describe the streaming shape.
- **`cyim-lsp/cyrius.cyml`** (sibling repo) — `[package].cyrius`
  5.9.16 → 5.10.10. No `[lib]` source change; consumer-side
  picks up the new toolchain without a tag bump (cyim's
  `[deps.cyim-lsp].tag` stays at `1.2.1`).

### Performance

Cold tokenize regresses as expected from vyakarana 2.0.0's
per-call alloc overhead — the streaming benefit (memory bound by
per-token state) only realizes for streaming consumers, and cyim
calls feed once with the whole buffer:

| Bench | 1.5.3 | 1.6.1 | Δ |
|-------|------:|------:|--:|
| `highlight_buf_1MB_cyrius` | 253 ms | 318 ms (avg of 3 runs) | **+25 %** |
| `highlight_buf_cache_hit_x1000` | 16 µs | 17.5 µs | **+10 %** |

Cache-hit path (the hot path during interactive editing) is
within sampling noise. 1MB cold is a one-shot at file open, so
the regression is invisible at the user-visible latency layer.
Full bench numbers logged in `tests/perf.bcyr` runs.

### Binary

- `build/cyim` (CYRIUS_DCE=1): **1,203,936 B** (+238,504 B over
  1.6.0's 965,432 B). Delta is dominated by vyakarana 2.2.1's
  45 bundled grammars vs 1.0.2's narrower set; `lib/vyakarana.cyr`
  is now 4,036 lines. The binary-size soft cap inherited from
  vyakarana's 1.13.0 ADR no longer applies cleanly to the
  consumer; reviewing in the 1.7.0 closeout.

### Verification

- `cyrius test` — **22 suites, 1047 assertions PASS**, 0 failures.
- `cyrius fuzz` — 3 PASS.
- `cyrius lint` — 0 warnings.
- `cyrius bench` — completed; numbers above.
- `CYRIUS_DCE=1 cyrius build` — clean.

### Migration notes (for future readers)

The 1.x → 2.x recipe in vyakarana's CHANGELOG is mechanical for
single-call consumers. cyim's only complication was preserving
the v1.x null-on-unregistered-grammar contract: `tokenize_source`
returned 0 on unknown grammar names; `tokenize_stream_new` does
the same, but `_feed` / `_finish` would dereference a null handle.
The explicit `if (s == 0) { return 0; }` covers that.

## [1.6.0] — 2026-05-07

**Minor — VIM-style marks (`m<letter>` / `'<letter>`).**

The first feature minor of the post-1.5.x cycle. Single theme:
marks. Per-buffer (a-z) and global (A-Z) namespaces, set via
`m<letter>` and jumped via `'<letter>`. Vim-muscle-memory feature
that vim users miss within ~2 days. ~150 LOC plus tests.

### Added

- `src/marks.cyr` — new module. Per-buffer marks: vec of 24 B
  records `{buf_ptr, key, offset}`; linear lookup (max 26
  entries per buffer × few buffers — small enough for naive
  walk). Global marks: 26 × 16 B static array indexed by
  `key - 'A'`; each slot is `{buf_ptr, offset}`. Sentinel for
  "unset" is `buf_ptr == 0` — the static array's default-zero
  state is therefore already valid as "all unset", so callers
  that skip `marks_init()` (e.g. fuzz harnesses) see a coherent
  state.
- Public API: `marks_init()` / `marks_set(b, key, offset)` /
  `marks_get(b, key) -> off or -1` /
  `marks_set_global(key, b, offset)` /
  `marks_get_global(key) -> rec ptr or 0` / `marks_count(b)`.
- `KEY_M = 109` and `KEY_QUOTE = 39` constants in `src/mode.cyr`
  — joins the existing `KEY_CTRL_W` / `KEY_G` prefix family.
- `bl_find_by_buf(s, b)` helper in `src/buflist.cyr` — reverse
  lookup from buf pointer to buflist index (used by global-mark
  cross-buffer jumps to resolve `bl_set_active`).

### Changed — `src/mode.cyr`

- NORMAL-mode dispatch now latches `m` and `'` as prefixes
  (alongside `Ctrl-W` and `g`). Generalized prefix-resolution
  branch handles all four:
  - `m<a-z>` → `marks_set(editor_buf(s), key, buf_cursor(...))`
  - `m<A-Z>` → `marks_set_global(key, editor_buf(s), buf_cursor(...))`
  - `'<a-z>` → `buf_move` to `marks_get(b, key)`, clamped to
    `buf_len(b)` defensively (post-delete drift safety)
  - `'<A-Z>` → resolve global mark; if buffer differs, switch
    via `bl_find_by_buf` + `bl_set_active` + `window_set_buf_idx`,
    then `buf_move`. Defensive guard: only proceed if `target_b`
    is non-zero (defends against stale buf pointers from closed
    buffers).
- All four mark dispatches return `ACT_NONE`. Marks don't
  participate in the action pipeline — the mode-dispatch path
  performs the work directly.

### Wiring — `src/main.cyr`

- `include "src/marks.cyr"` after `cyimrc.cyr`, before `mode.cyr`
  (mode.cyr's prefix dispatch calls `marks_set` / `marks_get`,
  so marks.cyr must come first in the TU).
- `marks_init()` called from `main()` after `cyim_lsp_init()`.

### Tests

- New `tests/marks.tcyr` — 50 assertions across 19 test groups:
  init / round-trip / multiple marks / overwrite / cross-buffer
  isolation / out-of-range key rejection / unset-key sentinel /
  global set + get + override / global out-of-range / dispatch
  integration (m<letter> sets at cursor; '<letter> jumps;
  unset-mark jump no-op; post-EOF mark clamped to buf_len;
  m<digit> swallowed; '<digit> swallowed; m<UPPER> sets global;
  '<UPPER> jumps within same buffer).
- `fuzz/driver.fcyr` — added `include "src/marks.cyr"` before
  `mode.cyr`. Fuzz exercises the new prefix dispatch under
  random keystrokes; surfaced (and fixed) a NULL-buf-ptr corner
  case where `marks_get_global` would return a stale-zero record
  if `marks_init` hadn't run. Fix: changed sentinel from
  `offset == -1` to `buf_ptr != 0`; added defensive
  `target_b != 0` guard in mode.cyr's `'<UPPER>` branch.

### Verification

- `cyrius build` (DCE) — OK; binary 965,432 B (+7,712 B over
  v1.5.3's 957,720 B; deltas: marks.cyr (~3.5 KB after DCE) +
  mode.cyr prefix branches (~2 KB) + bl_find_by_buf (~200 B) +
  marks_init wiring (~50 B) + tests aren't in the binary).
- `cyrius test` — **21 suites all PASS** (+1 marks.tcyr; 50 new
  assertions). 88 plugin assertions unchanged.
- `cyrius fuzz` — 3 PASS (driver fuzz exercises the new prefix
  paths against 5K random keystrokes).
- `cyrius smoke` — 1 PASS (LSP harness still green).
- `cyrius bench` — perf within noise of v1.5.3 (mark ops aren't
  in any benched workload; binary growth is +7.7 KB).
- `cyrius lint` — 0 warnings on touched files.
- `build/cyim --version` — `cyim 1.6.0`.

### Plugin ABI freeze unchanged

No plugin ABI surface changes. `KEY_M` / `KEY_QUOTE` join the
constant family but don't shift any existing symbol. Mark
storage is module-internal; not part of the plugin ABI. Plugin
prefix-keys (`plugin_register_normal_prefix_key`) continue to
work — built-ins (Ctrl-W, gg, m, ') still win on conflict per
ADR 0003 §3.

### Limitations / future work

- **No edit-time mark adjustment.** Vim shifts marks across
  edits (insertion shifts later marks forward; deletion shifts
  back; deletion crossing a mark invalidates it). cyim 1.6.0
  stores raw offsets and clamps to `buf_len(b)` on jump
  (defensive against post-delete drift). Edit-tracking is a
  1.6.x patch candidate.
- **No persistence** (vim's `viminfo`). Marks live in memory
  for the cyim session. Persistence is post-1.6 if the surface
  earns it.
- **No special marks** (`'.` last-edit, `''` last-jump,
  `'<` / `'>` selection bounds, etc.). Vim's special-mark set
  is large; cyim 1.6.0 ships only the named marks (a-z A-Z).
- **No backtick variant** (`` `<letter> `` for exact column
  vs. `'<letter>` for line). cyim's `'<letter>` already lands
  at the exact recorded offset (cyim is byte-oriented; "line"
  vs "exact column" is a non-distinction). Single primitive
  is enough.
- **No `:marks` ex-command** to list all set marks. `marks_count`
  + a future iteration helper would back this; deferred to
  1.6.x if asked.

## [1.5.3] — 2026-05-07

**Closes 3 of 4 LOW closeout findings from v1.5.2's audit.**
F-CO-2 stays informational (refactor wait-for-third-consumer);
F-CO-1 / F-CO-3 / F-CO-4 all addressed.

### Changed

- `cyrius.cyml [deps.cyim-lsp].tag` 1.2.0 → 1.2.1.
- `lib/cyim-lsp.cyr` regenerated by `cyrius deps`. cyim-lsp 1.2.1
  is the first real bundle source change since 1.0.3 (+77 lines:
  `_lsp_hex_digit` + `lsp_uri_decode`).

### Closeout finding fixes

#### F-CO-1 — multi-iter bench

`tests/perf.bcyr` converted from single-iter to multi-iter
sampling for the noise-prone short-runtime benches. Mutating
benches (gap-buffer fills) keep single-iter (multi-iter would
need fresh buffers each round, complicating the harness for no
signal gain).

| Bench | Iters | Result |
|---|---|---|
| `render_build_line_80c_x1000` | 10 | 250μs avg (min=249, max=253). The +18% at 1.5.1 (252μs single-iter vs. 214μs M6 baseline) was 1-iter sampling noise — multi-iter shows the perf is stable. |
| `highlight_buf_cache_hit_x1000` | 10 | 15μs avg (min=15, max=16). Slight improvement over M6's 17μs. |
| `search_forward_10MB_worst_case` | 3 | 102.1ms avg (min=101.6, max=102.5). Improvement over M6's 108ms. |
| `search_forward_10MB_best_case` | 3 | 778ns avg. |
| `search_forward_10MB_worst_case_ic` | 3 | 163.3ms avg. |
| `buf_move_10K_cycles_10MB` | 3 | 46.975ms avg (min=44.8, max=49.9). Improvement over M6's 51ms. |

`BENCHMARKS.md` updated with multi-iter v1.5.3 row + commentary
on the F-CO-1 verdict (no real regression — sampling noise).

#### F-CO-3 — defensive prefix-clear in `plugin_list_display`

`src/plugin.cyr` `plugin_list_display(s, items, count, on_select)`
now calls `editor_set_prefix(s, 0)` at the top, defensively
clearing any latched NORMAL-mode prefix (e.g. `KEY_G` after `g`).
Unreachable today (the only caller — `:lsp-find-refs` / `gr` —
completes dispatch before yielding), but the guard closes the
corner case once.

`tests/plugin.tcyr` extended: 85 → 88 assertions (+3 for the
prefix-clear case: latch KEY_G pre-display, verify prefix is 0
post-display, dismiss cleanly).

#### F-CO-4 — URL-decode for `file://` URIs

`src/plugins/lsp_glue.cyr` cross-file branches now call
`lsp_uri_decode(uri + 7)` (cyim-lsp 1.2.1 public bundle helper)
instead of slicing `uri + 7` raw. Files with spaces / non-ASCII
/ percent-encoded paths now load correctly via cross-file
goto-def + refs quickfix. Two call sites updated:
- `_cyim_lsp_ex_goto_def` cross-file branch
- `_cyim_lsp_on_ref_select`

Both surface a typed status message on decode failure (alloc
only — malformed escapes literal-pass per `lsp_uri_decode`'s
contract, so most decode "failures" don't reach this path).

### Verification

- `cyrius build` (DCE) — OK; binary 957,720 B (+1,352 B over
  v1.5.2's 956,368 B; deltas: F-CO-3 prefix-clear (~80 B),
  F-CO-4 lsp_uri_decode call sites + status messages (~400 B),
  cyim-lsp 1.2.1's `lsp_uri_decode` + `_lsp_hex_digit` linked
  in (~870 B), F-CO-1 bench loops (~50 B in tests/, not in
  binary).
- `cyrius test` — 20 suites all PASS, 88 plugin assertions
  (+3).
- `cyrius fuzz` — 3 PASS.
- `cyrius smoke` — 1 PASS.
- `cyrius bench` — multi-iter sampling shows the v1.5.x cycle
  perf is within noise of M6 baseline; no regressions.
- `cyrius lint` — 0 warnings on touched files.
- `build/cyim --version` — `cyim 1.5.3`.

### v1.5.x cycle status — closed (actionable findings)

The 1.5.x cycle's actionable closeout findings are now all
addressed:
- ~~F-CO-1~~ ✅ multi-iter bench, no real regression
- F-CO-2 — informational; defer to 3rd consumer per
  wait-for-third rule
- ~~F-CO-3~~ ✅ defensive prefix-clear shipped
- ~~F-CO-4~~ ✅ URL-decode shipped (closes the deferred LSP
  polish row simultaneously)

Remaining deferred LSP polish (carry-over candidates for 1.5.x
patches or 1.6.0): reference previews, open-in-split, arrow keys
in list mode.

1.6.0 may now open. See
[`docs/development/roadmap.md`](docs/development/roadmap.md).

## [1.5.2] — 2026-05-07

**Closeout cut for the 1.5.x cycle. Pure verification — no
runtime behaviour changes.**

Per cyim's CLAUDE.md "Closeout Pass" policy ("Run a closeout
pass before tagging X.Y.0 or X.0.0. Ship as the last patch of
the current minor"). All 11 audit steps walked end-to-end;
findings filed in
[`docs/audit/2026-05-07-1.5x-closeout.md`](docs/audit/2026-05-07-1.5x-closeout.md).

### Closeout audit summary

All 11 CLAUDE.md closeout steps PASS:

1. **Full clean test + fuzz + smoke** — `rm -rf build && cyrius
   deps && cyrius build` clean; `cyrius test` 20 suites, ~973
   assertions across the tcyr suite (plugin.tcyr 33 → 85 across
   the 1.x cycle; +52 from 1.4.2 / 1.4.3 / 1.5.0 / 1.5.1);
   `cyrius fuzz` 3 PASS; `cyrius smoke` 1 PASS
   (`tests/smcyr/lsp_fold.smcyr`); `cyrius lint` 0 warnings on
   touched files.
2. **Benchmark baseline** — within noise of historical
   [`BENCHMARKS.md`](BENCHMARKS.md). One sub-finding (F-CO-1)
   re render_build_line; tracked.
3. **Dead-code audit** — 359 dead symbols. All expected
   (frozen ABI surface per ADR 0004 + DCE-stripped stdlib). 0
   cyim-source true-dead.
4. **Refactor pass** — F-CO-2 flagged: "load uri + jump to lc"
   pattern at 2 instances; defer extraction until 3rd consumer
   per cyim's wait-for-third rule.
5. **Code review pass** — walked 1.4.0..1.5.1 diff
   end-to-end. F-CO-3 flagged (defense-in-depth: prefix-clear
   on `plugin_list_display`). No missed guards / off-by-ones /
   silently-ignored errors.
6. **Cleanup sweep** — 2 stale comments updated in
   `src/plugin.cyr` (referenced pre-1.4.0 state). No orphaned
   files; no unused includes.
7. **Security re-scan** — 0 sys_system uses; all new `var
   buf[N]` bounded; no unchecked syscalls. F-CO-4 flagged:
   URL-decode for `file://` URIs (UX, not security).
8. **Downstream check** — cyim-lsp 1.2.0 folds cleanly. Smoke
   confirms protocol path works against a real `cyrius-lsp`.
9. **Doc sync** — CHANGELOG, state.md, roadmap (rewritten this
   pass), ADR 0004 (1.4.2 + 1.5.0 amendments) all in sync.
10. **Version verify** — VERSION / cyrius.cyml / version_str /
    CHANGELOG header / git tag / `--version` all align.
11. **Full clean build** — OK from `rm -rf build`.

### Severity summary

| Severity | Count |
|---|---|
| CRITICAL | 0 |
| HIGH | 0 |
| MEDIUM | 0 |
| LOW | 4 (F-CO-1, F-CO-2, F-CO-3, F-CO-4) |

All 4 LOW findings are tracked in
[`docs/development/roadmap.md`](docs/development/roadmap.md)'s
1.5.x cycle as patch-sized items to address before 1.6.0.

### Documentation

- **`docs/development/roadmap.md`** — rewritten this pass:
  closed-milestones list trimmed (M0–M7 + v1.0–v1.4 verbose
  descriptions removed); deferred LSP work organized into a
  v1.5.x cycle section; closeout findings tracked as 1.5.x
  patch items; demand-gated table refreshed (clipboard /
  terminal / macros / folding / marks / `:make` / plugin-system
  refusal).
- **`docs/audit/2026-05-07-1.5x-closeout.md`** — new audit doc.
  All 11 closeout steps documented end-to-end; findings logged;
  severity triage (0 CRITICAL / 0 HIGH / 0 MEDIUM / 4 LOW).
- **`src/plugin.cyr`** — two stale comment blocks updated to
  reflect 1.4.0+ reality (production wiring active via
  cyim-lsp + trailing_ws; render layer paints diags).

### Verification

- `cyrius build` (DCE) — OK; binary 956,368 B (byte-identical
  to v1.5.1 modulo `_VERSION_STR_CYIM` — pure verification cut,
  no runtime code changes; comment edits don't affect codegen).
- `cyrius test` — 20 suites all PASS, no regressions.
- `cyrius fuzz` — 3 PASS.
- `cyrius smoke` — 1 PASS.
- `cyrius bench` — runs clean.
- `cyrius lint` — 0 warnings on touched files.
- `build/cyim --version` — `cyim 1.5.2`.

### Coordination

The 1.4.x → 1.5.x arc is closed out. Next minor (1.6.0) opens
after the 4 closeout findings ship as 1.5.x patches (or are
explicitly accepted as deferred). See roadmap §
"v1.5.x Cycle — Deferred LSP Polish + Closeout".

## [1.5.1] — 2026-05-07

**cyim-lsp 1.2.0 pickup — `:lsp-find-refs` / `gr` becomes a
navigable quickfix picker.** Closes the last deferred LSP UI gap
and the last named consumer of cyim 1.5.0's `plugin_list_display`
ABI. Pressing `gr` over a Cyrius symbol now pops up a bottom-
anchored picker showing every reference site as
`filename:line:col`. j/k navigates, Enter loads the file
(`plugin_buf_load_file` dedups against the active buflist) and
jumps the cursor; Esc/q dismisses. The status-bar count fallback
from 1.4.x / 1.5.0 is gone.

### Changed

- `cyrius.cyml [deps.cyim-lsp].tag` 1.1.0 → 1.2.0.
- `lib/cyim-lsp.cyr` regenerated by `cyrius deps` (banner-only —
  the cyim-lsp `[lib]` source is unchanged across the 1.0–1.2
  series; same 2228 lines).
- `cyrius.lock` updated for the new dist sha.

### Updated — `src/plugins/lsp_glue.cyr`

- `_cyim_lsp_ex_find_refs(s)` rewritten — drops the
  `_cyim_lsp_refs_msg` static buffer + status-bar count format.
  New flow: parse the response into parallel
  `(uri, line, char)` vecs, build labels, stash payload in
  module globals, call `plugin_list_display(s, labels, count,
  &_cyim_lsp_on_ref_select)`. Empty-result case still surfaces
  `"lsp: no references found"` instead of an empty popup.
- New helpers (mirror cyim-lsp 1.2.0's reference glue):
  - `_cyim_lsp_parse_refs(body, blen, uris, lines, chars)` —
    walks the response array using the bundle's
    `_lsp_diags_find` / `_lsp_diag_parse_int` helpers.
  - `_cyim_lsp_label_for_ref(uri, line, char)` — formats
    `filename:line:col` (1-indexed display, last path segment
    of the URI).
  - `_cyim_lsp_on_ref_select(s, idx)` — `plugin_list_display`
    callback. Looks up `(uri, line, char)` at idx, calls
    `plugin_buf_load_file`, materializes content, converts
    `(line, char)` → byte offset, `buf_move`s.
- New module-level globals: `_cyim_lsp_refs_uris`,
  `_cyim_lsp_refs_lines`, `_cyim_lsp_refs_chars`. Single picker
  active at a time; second `:lsp-find-refs` replaces them
  cleanly per `plugin_list_display` semantics.

### Tests / verification

- `cyrius build` (DCE) — OK; binary 956,368 B (+2,856 B over
  v1.5.0's 953,512 B; deltas: refs parser + label builder +
  on_select callback + module globals).
- `cyrius test` — 20 suites all PASS, no regressions.
- `cyrius fuzz` — 3 PASS.
- `cyrius smoke` — 1 PASS (`tests/smcyr/lsp_fold.smcyr` still
  green; protocol path unchanged).
- `cyrius lint` — 0 warnings on touched files.
- `build/cyim --version` — `cyim 1.5.1`.

### What's now user-visible (full LSP surface)

With cyim 1.5.1 + cyim-lsp 1.2.0:

- `gd` over a symbol → goto-def (same-file: cursor moves; cross-
  file: file loads + cursor jumps).
- `gr` over a symbol → references quickfix popup; j/k/Enter to
  navigate + jump; Esc/q to dismiss.
- `:lsp-goto-def`, `:lsp-find-refs`, `:lsp-restart`, `:lsp-status`
  all continue to work; the keymap surfaces are additional, not
  replacements.
- Server-pushed diagnostics → status-segment counts + inline
  render via `diagnostic_provider`.
- `gg` (built-in start-of-file) wins on conflict against any
  plugin attempt to bind `(KEY_G, 'g')`.

### Still deferred (post-cyim 1.5.x)

- URL-encoded `file://` URIs (e.g. spaces) — paths with
  percent-encoded bytes won't load.
- Reference previews — labels show `filename:line:col` only;
  no source-line snippets.
- Open-in-split — selecting a ref switches the active buffer's
  window. Future cyim ABI extension.

## [1.5.0] — 2026-05-07

**Minor — `plugin_list_display` ABI: a bottom-anchored popup picker.**

Closes the third deferred ABI from cyim 1.4.2's ADR 0004 amendment
("`plugin_list_display` is the size of a minor release, not a
patch — popup-overlay subsystem"). v1.5.0 ships the picker with a
modest, focused shape: bottom-anchored, j/k/Enter/Esc/q surface,
single active list at a time, no nested stacking. cyim-lsp 1.1.x
or 1.2.0 will activate `:lsp-find-refs` as a navigable quickfix
on top.

### Added — plugin ABI

- `plugin_list_display(s, items, count, on_select)` — display a
  popup picker over the bottom of the buffer area. Items: a vec
  of NUL-term cstrings (caller-owned for the lifetime of the
  picker). on_select signature: `fn(s, index) -> 0`. Storage is
  module-global — only one list at a time; calling
  `plugin_list_display` while another list is up replaces the
  old (the old `on_select` is dropped without firing).
- `plugin_list_active()` / `_count()` / `_index()` / `_items()` —
  public accessors. Tests + the render layer use these instead of
  reaching into the underlying globals.
- Internal helpers: `_plugin_list_dismiss` / `_plugin_list_next` /
  `_plugin_list_prev` / `_plugin_list_select(s)`. Driven by
  `editor_dispatch`'s list-mode interception path; plugins
  normally don't call these.

### Added — dispatch interception

- `editor_dispatch` (`src/mode.cyr`) — at the very top, before
  any mode-specific dispatch, when `_plugin_list_active == 1`:
  - `j` / `k` → next / prev (clamped at 0 and count - 1)
  - `Enter` / `LF` → fire `on_select(s, current_index)` then dismiss
  - `Esc` / `q` → dismiss without firing
  - All other keys swallowed; return ACT_NONE so motion / edit
    pipelines stay no-ops and the buffer stays clean
  - **Order matters in `_plugin_list_select`:** dismiss first,
    then call `on_select` — lets the callback call
    `plugin_list_display` again for chained pickers without
    leaking active state.
- Arrow keys NOT bound at v1.5.0 (would require driver-side
  `editor_feed` changes). The j/k/Enter/Esc/q surface is the
  documented input set.

### Added — popup overlay rendering

- `_render_list_overlay(s, rows, cols)` (`src/render.cyr`) —
  drawn last in `render_frame`, after both buffer rows AND
  `render_status`. Overlays the bottom of the buffer area
  (rows-N..rows-1) while leaving the status row (row `rows`)
  visible. Window-start auto-scrolls to keep the current
  selection in view; cap at 10 visible rows.
- Reverse-video on the current row (`\x1b[7m`...`\x1b[0m`),
  padded to full width so the highlight extends edge-to-edge.
  Item labels truncated to `cols`.
- Terminal cursor parked at column 1 of the highlighted row, so
  the focus indicator matches the visible highlight (the buffer-
  cursor positioning above is overridden when list is active).
- Both single-window (`render_frame`) and multi-window
  (`_render_frame_multi`) paths invoke the overlay before
  returning.

### Tests

- `tests/plugin.tcyr` extended: 58 → 85 assertions (+27 across
  12 new groups — display latches state, j/k navigation, clamping,
  buffer untouched during list mode, Enter / LF fire on_select,
  Esc / q dismiss without firing, dispatch resumes normal mode
  after dismiss).
- `tests/perf.bcyr` — added `include "src/plugin.cyr"` (was the
  only test file missing the include; now matches the 15 others)
  and a `plugin_init()` call in `main()`. Required because
  `mode.cyr` references `_plugin_list_active` directly — narrow
  test files that include `mode.cyr` must also include
  `plugin.cyr` to satisfy the var ref. `cyrius bench tests/perf.bcyr`
  now runs clean.
- `cyrius test` — 20 suites all PASS.
- `cyrius fuzz` — 3 PASS.
- `cyrius bench` — runs clean across all 9 perf cases.
- `cyrius smoke` — 1 PASS (LSP harness still green).
- `cyrius lint` — 0 warnings on touched files.

### Verification

- `cyrius build` (DCE) — OK; binary 953,512 B (+3,064 B over
  v1.4.3's 950,448 B; deltas: list-display ABI + helpers
  (~600 B), dispatch interception block (~250 B),
  `_render_list_overlay` (~1.5 KB), padding / accessor
  scaffolding (~700 B)).
- `build/cyim --version` — `cyim 1.5.0`.
- ABI compatibility: `plugin_list_display` is additive — cyim 1.x
  ABI freeze (ADR 0004) holds. No frozen-from-1.3.6 symbol
  changed shape.

### Coordination — cyim-lsp 1.1.x / 1.2.0

- Today, `:lsp-find-refs` and `_cyim_lsp_gr` (cyim-lsp 1.1.0)
  surface only a count in the status bar. With cyim 1.5.0
  shipping, cyim-lsp can build per-reference cstring labels
  ("FILE:LINE:COL — preview"), call `plugin_list_display(s,
  labels, count, on_select)` where `on_select(s, idx)` looks up
  the corresponding `(uri, line, char)` from a parallel payload
  vec, calls `plugin_buf_load_file(s, dest_path)`, and
  `buf_move`s to the destination.
- Targeting cyim-lsp 1.1.x (additive within the 1.1 series) or
  1.2.0 (clean signaling that the consumer-side surface grew
  meaningfully).

## [1.4.3] — 2026-05-07

**cyim-lsp 1.1.0 pickup — `gd` / `gr` and cross-file goto-def
activate.** The 1.4.2 ABI extensions now have a live consumer:
cyim-lsp 1.1.0's reference glue uses
`plugin_register_normal_prefix_key` (binds `gd` → goto-def, `gr`
→ find-refs) and `plugin_buf_load_file` (cross-file definition
jumps). User-visible: pressing `g` then `d` over a Cyrius
symbol jumps to its definition; `g` then `r` shows reference
count; cross-file definitions actually jump to the destination
file (was: "cross-file jump deferred" status message).

### Changed

- `cyrius.cyml [deps.cyim-lsp].tag` 1.0.3 → 1.1.0.
- `lib/cyim-lsp.cyr` regenerated by `cyrius deps` (banner-only
  change — cyim-lsp's `[lib]` source unchanged at 1.1.0; same
  2228 lines).
- `cyrius.lock` updated for the new dist sha.

### Updated — `src/plugins/lsp_glue.cyr`

- Added `_cyim_lsp_gd(s)` and `_cyim_lsp_gr(s)` handlers — both
  delegate to the existing ex-command implementations
  (`_cyim_lsp_ex_goto_def`, `_cyim_lsp_ex_find_refs`) and return
  ACT_NONE so the prefix-dispatch pipeline gets a clean action_id.
- `_cyim_lsp_ex_goto_def(s)` cross-file branch — previously
  `editor_set_status(s, "lsp: definition in another file
  (cross-file jump deferred)"); return 0;`. Now strips `file://`
  prefix from the destination URI, calls
  `plugin_buf_load_file(s, dest_path)`, materializes the loaded
  buffer's content via `_cyim_lsp_buf_to_flat`, converts
  `(line, character)` to a byte offset via
  `lsp_pos_lc_to_offset`, and `buf_move`s the new buffer's
  cursor to the destination. Same-file branch unchanged.
- `cyim_lsp_init()` — registers `(KEY_G, 'd', _cyim_lsp_gd)` and
  `(KEY_G, 'r', _cyim_lsp_gr)` via `plugin_register_normal_prefix_key`.
  Built-ins win on conflict, so `gg` (cyim's
  `ACT_MOVE_FILE_START`) shadows any plugin attempt to bind
  `(KEY_G, 'g')`.

### Deferred (still waiting on cyim 1.5.0)

- **Reference quickfix list** — `:lsp-find-refs` and `gr`
  surface only a count in the status bar. The popup-overlay
  ABI (`plugin_list_display`) is a v1.5.0 minor; cyim-lsp 1.1.x
  or 1.2.0 will activate the navigable list on top.
- **URL-encoded `file://` URIs** — the cross-file branch slices
  bytes 7+ as the absolute path, no percent-decoding. Files
  with spaces / non-ASCII in paths won't load. Deferred until
  the corner case surfaces.

### Tests / verification

- `cyrius build` (DCE) — OK; binary 950,448 B (+560 B over
  1.4.2's 949,888 B; gd/gr handler bodies + prefix-key
  registrations + cross-file load + materialize-and-jump path).
- `cyrius test` — 20 suites all PASS (no regressions).
- `cyrius fuzz` — 3 PASS.
- `cyrius smoke` — 1 PASS (`tests/smcyr/lsp_fold.smcyr` from
  1.4.1 still green; protocol path unchanged).
- `cyrius lint` — 0 warnings on touched files.
- `build/cyim --version` — `cyim 1.4.3`.

## [1.4.2] — 2026-05-07

**Plugin ABI extensions — additive surface for cyim-lsp 1.1.0
to consume.** Two new public registrations + one operation,
plus the long-stubbed `gg` motion finally lands. All additive
per ADR 0004's freeze terms — no breaking changes to the 1.x
ABI surface.

### Added — plugin ABI

- `plugin_register_normal_prefix_key(prefix, key, fp)` — register
  a two-byte NORMAL-mode sequence (e.g. `(KEY_G, 'd')` → fp).
  Plugin fp signature: `fn(s) -> action_id`. Plugin-returned
  actions flow through cyim's standard motion / edit pipelines
  in `editor_step`. Built-ins win on conflict per ADR 0003 §3.
  Plugin prefix-keys are not permitted to drive mode transitions
  (the prefix dispatch returns immediately, bypassing
  MODE_NORMAL's transition guards) — plugins that need mode
  changes register an `ex_command` instead. Storage: 24 B record
  `{prefix, key, fp}` in `_plugin_normal_prefix_keys` vec.
- `plugin_buf_load_file(s, path)` — load a NUL-term cstring
  path into a new buffer + switch the editor's active buffer to
  it. Wraps the same dedup / buflist / window-update bookkeeping
  `:e <file>` uses. Returns the buf ptr on success, 0 on failure
  (sets `editor_last_error` for typed reporting:
  `ERR_NO_FILE_NAME`, `ERR_FILE_NOT_FOUND`, `ERR_FILE_TOO_LARGE`).
  Use case: cyim-lsp 1.1.0+ cross-file goto-def.

### Added — built-ins

- `ACT_MOVE_FILE_START = 109` — finally wired. `motion_apply`
  routes it to `motion_file_start` (returns position 0). The
  function existed since M1 as a stub; multi-byte input
  dispatch needed the v1.4.2 prefix-dispatch generalization
  before `gg` could resolve.
- `KEY_G = 103` — new prefix constant. NORMAL-mode `g` sets
  `editor_prefix(s)`; the next byte resolves: `gg` →
  `ACT_MOVE_FILE_START` (built-in), anything else falls
  through to plugin lookup.

### Changed — internals

- `editor_dispatch` (`src/mode.cyr`) — prefix handling
  generalized beyond the original Ctrl-W special case. When
  `editor_prefix(s)` is non-zero, dispatch on the prefix value:
  Ctrl-W → window navigation (unchanged); KEY_G → built-in `gg`
  + plugin lookup; any other prefix → plugin lookup only. The
  `if (editor_prefix(s) == KEY_CTRL_W)` block became
  `if (editor_prefix(s) != 0)` with branches per prefix value.
- `_buf_load_file_into_active(s, path)` (`src/command.cyr`,
  new) — extracted from `_cmd_e` so both `:e <file>` and
  `plugin_buf_load_file` share the dedup + load + buflist +
  window-update bookkeeping. `_cmd_e` now thin-wraps the
  helper. Behaviour-neutral refactor.
- `motion_file_start(b)` comment updated to reflect that
  multi-byte dispatch IS now wired (was: "not yet wired in
  mode.cyr").

### Tests

- `tests/plugin.tcyr` extended: 33 → 58 assertions (+25 across
  9 new test groups — prefix-key registration, lookup,
  dispatch flow, conflict resolution, plugin_buf_load_file
  load + dedup + missing-file + null-path error paths).
- `cyrius test` — 20 suites all PASS.
- `cyrius fuzz` — 3 PASS.
- `cyrius smoke` — 1 PASS (the cyim-lsp protocol harness from
  1.4.1 still green).
- `cyrius lint` — 0 warnings (touched files); pre-existing
  `src/cli.cyr` line-length warning unchanged.

### Verification

- `cyrius build` (DCE) — OK; binary 949,888 B (+1,872 B over
  v1.4.1's 948,016 B; deltas: prefix-key registry vec + record
  helper + lookup walker (~600 B), generalized dispatch path
  (~400 B), `_buf_load_file_into_active` extraction +
  plugin_buf_load_file wrapper (~700 B), wired
  ACT_MOVE_FILE_START / `motion_file_start` cases (~150 B)).
- `build/cyim --version` — `cyim 1.4.2`.
- ABI compatibility: cyim-lsp 1.0.3 (the live consumer) doesn't
  use the new ABIs yet; the additive surface is unlinked-but-
  present until cyim-lsp 1.1.0 picks it up. DCE will keep it
  out of the binary if no consumer references it (current
  binary delta reflects the test fixtures + extracted helper,
  not registry surface that has no caller).

### Coordination with cyim-lsp

- cyim-lsp 1.1.0 (planned next) will activate `gd` / `gr` via
  `plugin_register_normal_prefix_key(KEY_G, 'd', ...)` and
  `plugin_register_normal_prefix_key(KEY_G, 'r', ...)`, plus
  cross-file goto-def via `plugin_buf_load_file`. The current
  consumer-glue stubs (`_cyim_lsp_gd`, `_cyim_lsp_gr`) and the
  cross-file deferred path in `_cyim_lsp_ex_goto_def` become
  active.
- Reference quickfix list (`:lsp-find-refs` showing a
  navigable list) waits for cyim 1.5.0's `plugin_list_display`
  ABI — the popup-overlay subsystem is the size of a minor
  release, not a patch.

## [1.4.1] — 2026-05-07

**Patch — picks up cyim-lsp 1.0.3's subprocess env fix; first
`cyrius smoke` harness lands.**

cyim-lsp 1.0.3 fixes the empty-envp regression that broke
`/usr/bin/env cyrius-lsp` lookup in v1.0.0–v1.0.2 (the child
had no `PATH`, so the default lazy-start path silently failed).
The bug was surfaced by writing the first end-to-end smoke
harness for the 1.4.0 fold-in — `tests/smcyr/lsp_fold.smcyr`,
which spawns cyrius-lsp via the bundled API and asserts the
initialize handshake completes. That harness is the
"fold-in dry-run against a real consumer" the v1.0.0 freeze
should have included (cyim-lsp ADR 0001 v1.0.2 amendment §
process consequence); now cyim has it.

### Changed

- `cyrius.cyml [deps.cyim-lsp].tag` 1.0.2 → 1.0.3.
- `lib/cyim-lsp.cyr` regenerated (symlink retargeted by
  `cyrius deps`); distfile 2163 → 2228 lines.
- `cyrius.lock` updated for the new dist sha.

### Added

- `tests/smcyr/lsp_fold.smcyr` (76 lines) — first cyim
  `.smcyr` harness. Exercises `lsp_client_start_default()` →
  spawn cyrius-lsp → initialize handshake → describe →
  clean stop → idempotent restart → clean stop. 13 assertions,
  all PASS under `cyrius smoke`. cyim's narrow tcyr suite
  validates the consumer-side glue compiles + registers; this
  smoke validates the wire actually carries traffic.

### Verification

- `cyrius build` — OK; binary 948,016 B (+800 B over 1.4.0's
  947,216 B; +800 B is the `_lsp_proc_envp_from_self` helper +
  /proc/self/environ read path inherited from cyim-lsp 1.0.3).
- `cyrius test` — 20 suites all PASS (no regressions).
- `cyrius fuzz` — 3 PASS.
- `cyrius smoke` — **1 PASS**, 13/13 assertions. Confirms
  `[cyrius-lsp] initialized` in stderr — the server received
  + responded to our LSP initialize message.
- `cyrius lint` — 0 warnings on touched files (pre-existing
  `src/cli.cyr` line-length warning unchanged).

### Process

- The `tests/smcyr/` directory is now active (was scaffolded
  but empty). Future smoke harnesses for other surfaces land
  here and run under `cyrius smoke` alongside the .tcyr / .fcyr
  / .bcyr suites.

## [1.4.0] — 2026-05-07

**Minor release — first non-trivial external plugin folded in.**
cyim 1.4.0 picks up [cyim-lsp 1.0.2](https://github.com/MacCracken/cyim-lsp)
via the sandhi pattern: `[deps.cyim-lsp]` in `cyrius.cyml` pulls
the bundled distfile (`dist/cyim-lsp.cyr`) at tag `1.0.2`;
`include "lib/cyim-lsp.cyr"` brings the protocol/state code into
cyim's TU; `src/plugins/lsp_glue.cyr` (cyim-side glue, adapted
from cyim-lsp's reference at `docs/examples/cyim_glue.cyr`) wires
six hook callbacks + four `:lsp-*` ex-commands against cyim's
plugin ABI (frozen at 1.3.6 / ADR 0004).

This is the milestone the 1.3.x ABI work (1.3.4 plugin scaffold →
1.3.5 hook surface → 1.3.6 ABI freeze → 1.3.7 closeout) was
building toward. The bundle is genuinely self-contained per
cyim-lsp's ADR 0001 v1.0.2 amendment — every symbol resolves
against the bundle + cyrius stdlib with zero references to
cyim-side editor symbols. Result: narrow tests like
`tests/buffer.tcyr` continue to compile cleanly even with the
plugin TU folded in (the structural failure mode of the original
v1.0.0 fold-in attempt).

### Added

- `[deps.cyim-lsp]` in `cyrius.cyml` — git
  `https://github.com/MacCracken/cyim-lsp.git`, tag `1.0.2`,
  modules `["dist/cyim-lsp.cyr"]`. Mirrors the vyakarana entry
  shape.
- `lib/cyim-lsp.cyr` — symlink to `~/.cyrius/deps/cyim-lsp/1.0.2/dist/cyim-lsp.cyr`,
  resolved by `cyrius deps`. SHA recorded in `cyrius.lock`.
- `src/plugins/lsp_glue.cyr` (382 lines) — cyim-side glue:
  buffer materialization (`_cyim_lsp_buf_to_flat`), six hook
  callbacks (`_cyim_lsp_post_save`, `_cyim_lsp_post_change`,
  `_cyim_lsp_status_segment`, `_cyim_lsp_diagnostic_provider`,
  `_cyim_lsp_gd`/`_cyim_lsp_gr` reserved), four ex-command
  handlers (`_cyim_lsp_ex_restart`, `_cyim_lsp_ex_status`,
  `_cyim_lsp_ex_goto_def`, `_cyim_lsp_ex_find_refs`), and
  `cyim_lsp_init()` registering them all.
- `src/main.cyr` includes:
  - `include "lib/cyim-lsp.cyr"` after `lib/vyakarana.cyr`
  - `include "src/plugins/lsp_glue.cyr"` after `trailing_ws.cyr`
  - `cyim_lsp_init()` call after `trailing_ws_init()` in `main()`

### User-visible features

- **Diagnostics** — typing in a `.cyr` file lazily spawns
  `cyrius-lsp`, sends `textDocument/didOpen` / `didChange`
  notifications, and renders server-pushed `publishDiagnostics`
  inline (gutter glyphs / underlines per cyim's existing
  diagnostic-render layer) and as a status-segment count
  (`E:N W:M I:K H:L`).
- **`:lsp-restart`** — kill + respawn `cyrius-lsp`. Useful after
  upgrading the cyrius toolchain.
- **`:lsp-status`** — print server pid + describe state.
- **`:lsp-goto-def`** — `textDocument/definition` request,
  same-file cursor jump on response (cross-file deferred until
  cyim ships a `plugin-buf-load-file` ABI).
- **`:lsp-find-refs`** — `textDocument/references` request,
  status-bar count of reference sites (quickfix list deferred
  until cyim ships a `plugin-list-display` ABI).

### Tests / verification

- `cyrius test` — 20 suites all PASS (driver: 61, plugin: 33,
  trailing_ws: 24, plus 17 narrow .tcyr suites). Critical
  assertion: narrow tests like `tests/buffer.tcyr` compile
  cleanly with `lib/cyim-lsp.cyr` in the TU — the
  structural failure that blocked the v1.0.0 fold-in attempt
  is gone.
- `cyrius fuzz` — 3 PASS.
- `cyrius lint` — 0 warnings on all touched files (one
  pre-existing line-length warning in `src/cli.cyr` unchanged).
- `cyrius build` (DCE) — OK; `build/cyim 1.4.0` resolves
  `--version` correctly via the regenerated `src/version_str.cyr`.

## [1.3.7] — 2026-05-06

Patch release — **closeout pass before v1.4.0**. Final cyim-side
audit per CLAUDE.md's Closeout Pass policy ("Run a closeout pass
before tagging X.Y.0 ... Ship as the last patch of the current
minor"). No code changes — pure verification + dead-code-floor
record + doc sync. The 1.3.x ABI work (1.3.0 niyama flavors →
1.3.6 ABI freeze) is now closed out and v1.4.0 has a clean base
for cyim-lsp pickup.

cyim-lsp v0.1.0 scaffolded today as a sibling repo (`MacCracken/cyim-lsp`)
following the sandhi pattern; v1.4.0 picks it up once cyim-lsp's
v0.5.0 (publishDiagnostics → diagnostic_provider) ships per the
cyim-lsp roadmap.

### Closeout audit summary

All 11 closeout steps per CLAUDE.md passed:

1. **Full test + fuzz** — clean tree (`rm -rf build && cyrius
   deps && CYRIUS_DCE=1 cyrius build`); cyrius test 14 suites
   all PASS, driver smoke 20/20, cli_smoke 118/118, integration
   smoke PASS, cyrius fuzz 3/3, cyrius lint 0 warnings.
2. **Benchmark baseline** — deferred (cyim has no
   bench harness; benchmarks land at the v1.4.x perf-pass).
3. **Dead code audit** — see § Dead-code floor below.
4. **Refactor pass** — none warranted; 1.3.x additions occupy
   bounded slots (six `_dispatch_<verb>` parsers parallel-by-
   design; `_re_*` flavor dispatch is DCE-friendly; plugin
   fire-points are distinct).
5. **Code review** — walked diff `1.3.0..HEAD` end-to-end;
   no missed guards, off-by-ones, silently-ignored errors.
6. **Cleanup sweep** — no stale comments, no orphaned files,
   no unused includes. Empty `docs/development/issues/`
   (only `archive/` subdir from BUG-001 retirement).
7. **Security re-scan** — no new `sys_system` / `exec` /
   unchecked syscalls in 1.3.x diffs. 3 new `var buf[N]`
   declarations (all in `src/plugins/trailing_ws.cyr` and
   `src/render.cyr`), all bounded with documented use.
8. **Downstream check** — agnoshi / aethersafha still
   "Planned" in state.md consumers table; cyim-lsp v0.1.0
   is now the first realised plugin consumer (scaffold
   only at this version).
9. **Doc sync** — CHANGELOG / roadmap / state / CLAUDE.md
   all current and consistent through this entry.
10. **Version verify** — `VERSION` 1.3.7, `cyrius.cyml`
    indirection via `${file:VERSION}`, `src/version_str.cyr`
    `_VERSION_STR_CYIM = "cyim 1.3.7\n"`, CHANGELOG header,
    intended git tag `1.3.7` all match.
11. **Full clean build** — passed (binary 899,488 B, byte-
    identical to v1.3.6).

### Dead-code floor

24 cyim-source functions are DCE-stripped from the binary as of
v1.3.7. Categorised:

**7 plugin ABI public surface** (intentional — frozen at ADR 0004
for plugin authors; cyim itself doesn't call these):
`diag_line`, `diag_msg`, `diag_severity`, `plugin_last_diags`,
`plugin_register_ex_command`, `plugin_register_normal_key`,
`plugin_register_post_save_hook`, `_plugin_keyed_record_new`.

**17 legacy helpers** held over from M2-M4, stable across many
minors (kept; CLAUDE.md "wait for the third instance"):
`buf_cap`, `buf_gap`, `editor_cfg_line_numbers`,
`editor_cfg_tabstop`, `editor_drive`, `editor_last_error`,
`editor_run`, `editor_set_mode`, `lang_index`, `lang_is_valid`,
`motion_file_start`, `tty_cursor_hide`, `tty_cursor_show`,
`visual_selection_hi`, `visual_selection_lo`,
`window_count_leaves`.

No removals — both groups have plausible future consumers
(plugin authors for the public ABI; cyim's own future features
or cyim-lsp's eventual cursor-during-fetch indicator etc. for
the legacy helpers). Recording the floor here so future closeout
passes can compare.

### Notes

- **No source changes.** Pure verification cut.
- **No cyrius toolchain bump.** Pin stays at 5.9.16 (set in
  v1.3.6).
- **v1.4.0 unblocked, awaiting cyim-lsp v0.5.0.** The cyim-side
  pickup will be a 2-line change: `[plugins.cyim-lsp]` block in
  `cyrius.cyml` + `include "lib/cyim-lsp.cyr"` in `src/main.cyr`
  + `cyim_lsp_init()` call in `main()` after `plugin_init()` and
  `trailing_ws_init()`.

### Binary

- `build/cyim` — DCE build size: **899,488 B** (byte-identical
  to v1.3.6). No source changes; toolchain unchanged.

## [1.3.6] — 2026-05-06

Patch release — **plugin ABI frozen + cyrius pin 5.9.13 → 5.9.16**.
Two complementary cuts:

1. **ADR 0004 freezes the plugin ABI surface** at the v1.3.5
   shape. All six hook registration functions, their callback
   signatures, the 24 B diag record layout, and the four
   `DIAG_*` severity constants are now stable across cyim 1.x.
   Plugin authors (cyim-lsp at v1.4.0; future external plugins
   via the sandhi pattern) can target this contract with the
   confidence that backwards-incompatible changes wait for
   cyim 2.x. Hook expansion within 1.x continues to require an
   ADR per ADR 0003 §3.
2. **Cyrius toolchain bump 5.9.13 → 5.9.16**. Re-vendored
   `lib/fs.cyr` lost the `dir_walk_with_prunes` helper
   (introduced and removed upstream between 5.9.13 and 5.9.16)
   — cyim doesn't consume that function, so the removal is
   benign and DCE-stripped. Binary is **byte-identical** to
   v1.3.5 (899,488 B): the changed stdlib paths aren't consumed
   by cyim at all, so DCE delivers an exact match.

No source changes in cyim's own code. Pure doc cut + toolchain
re-vendor.

### Added

- **`docs/adr/0004-plugin-abi-freeze.md`** (350 lines) —
  formalises the frozen surface: hook registration functions,
  callback signatures, diag record layout, severity constants,
  compatibility envelope (stable across 1.x; additions allowed;
  breaking changes need 2.x). Documents what's NOT frozen
  (internal `_plugin_*` helpers, registry vec layouts,
  render-side inline diag paint) and three alternatives that
  were considered and rejected.

### Changed

- **Cyrius toolchain pin**: `5.9.13` → `5.9.16` in `cyrius.cyml
  [package].cyrius`. All gates green: cyrius test 33/33,
  cli_smoke 118/118, integration smoke PASS, cyrius fuzz 3/3,
  lint 0 warnings.
- Re-vendored `lib/fs.cyr` from the new toolchain.
  `dir_walk_with_prunes` removed (upstream churn; cyim doesn't
  consume it).

### Notes

- **No external plugin migration yet.** trailing_ws stays
  inline in `src/plugins/trailing_ws.cyr`. Promotion to a
  separate `cyim-trailing-whitespace` repo via the sandhi
  pattern remains gated on upstream cyrius adding first-class
  `[plugins.<name>]` parsing — currently we use the
  `[deps.<name>]` syntactic equivalence per ADR 0003 §4.
- **v1.4.0 unblocked.** With the ABI frozen, cyim-lsp can
  proceed: subprocess spawn of `cyrius-lsp`, JSON-RPC framing
  on pipes, `textDocument/didSave` via post_save_hook,
  `textDocument/didChange` via post_change_hook,
  `publishDiagnostics` via diagnostic_provider, status segment
  for diag count, `gd` / `gr` keymaps via normal_key, ex
  commands via `:lsp-restart` / `:lsp-status`. Lands as a new
  `MacCracken/cyim-lsp` repo with `[plugins.cyim-lsp]` in
  cyrius.cyml.

### Binary

- `build/cyim` — DCE build size: **899,488 B** (byte-identical
  to v1.3.5). The cyrius 5.9.13 → 5.9.16 stdlib paths cyim
  consumes are byte-equivalent after DCE; the changed paths
  (`dir_walk_with_prunes` removal, etc.) aren't consumed by
  cyim at all. Pure documentation cut from cyim's binary
  perspective.

## [1.3.5] — 2026-05-06

Patch release — **plugin ABI proven end-to-end** with the first
working plugin. Wires the four remaining hook fire-points into
cyim's render / mode-dispatch / command-parser paths
(`status_segment`, `normal_key`, `ex_command`,
`diagnostic_provider`) and ships the trailing-whitespace
highlighter (`src/plugins/trailing_ws.cyr`) as the proving-ground
consumer. All six hooks per ADR 0003 §3 are now active; the ABI
is one real plugin away from earning its v1.3.6 freeze (ADR 0004).

The trailing_ws plugin is intentionally inline in cyim's tree
rather than an external `cyim-trailing-whitespace` repo. v1.3.5
is the ABI's proving ground; once the surface freezes (1.3.6),
the plugin can promote to the sandhi pattern alongside vyakarana
and niyama.

CLAUDE.md's Work Loop step 3 + Closeout Pass step 1 now call out
`cyrius fuzz` explicitly so the v1.3.4 single-pass-include CI gap
doesn't bite anyone again.

### Added

- **`src/plugins/trailing_ws.cyr`** (140 lines) — first inline
  cyim plugin. Registers three hooks: `post_change_hook`
  recomputes the line-set on every buffer mutation,
  `diagnostic_provider` emits one `DIAG_HINT` entry per
  trailing-ws line, `status_segment` renders `TWS:N` (omits the
  segment when N == 0). Recompute is full-buffer-walk per
  change.
- **`trailing_ws_init()`** call in `src/main.cyr:main()` after
  `plugin_init()`.
- **DIAG_* constants** + **`diag_new(line, severity, msg)`**
  helper + accessors in `src/plugin.cyr`. The 24 B record shape
  pinned at v1.3.5.
- **`_plugin_render_collect_diagnostics(s)`** + **`plugin_last_diags()`**
  in `src/plugin.cyr` — fires every render frame from
  `render_frame`; populates a fresh diag vec globally for tests
  + future render-side inline-paint integration.
- **`tests/trailing_ws.tcyr`** (140 lines, 24 assertions across
  8 groups) — trailing-ws end-to-end behaviour.

### Changed

- **`src/render.cyr:render_status`** — appends plugin
  status_segment output after the dirty indicator, separated by
  ` | `.
- **`src/render.cyr:render_frame`** — calls
  `_plugin_render_collect_diagnostics(s)` once per frame.
- **`src/mode.cyr:editor_dispatch`** NORMAL-mode arm — falls
  through to `_plugin_lookup_normal_key(key)` after built-in
  keymap miss. Built-ins win on conflict per ADR 0003 §3.
- **`src/command.cyr:command_execute`** — falls through to
  `_plugin_lookup_ex_command(name)` after every built-in `:cmd`
  comparison misses. Materialises the cmdbuf bytes as NUL-term
  cstring for the lookup. Built-ins win.
- **Test files (4)**: `tests/{cyimrc,render,motion,dispatch}.tcyr`
  added `include "src/plugin.cyr"` immediately before
  `include "src/mode.cyr"` (single-pass-resolution).
- **CLAUDE.md** — Work Loop step 3 now reads "Test + benchmark +
  fuzz additions" with explicit guidance for src files in
  `driver/command/buffer/mode/edit/insert.cyr`. Closeout Pass
  step 1 broadened from "all `.tcyr` pass" to "all `.tcyr` pass;
  `cyrius fuzz` passes all `.fcyr` harnesses". Closes the
  v1.3.4-shipped-then-CI-failed-fuzz gap.
- **`tests/plugin.tcyr`** extended with 4 new groups (33 total
  assertions, was 27) — `editor_dispatch` routing unmapped
  NORMAL keys to plugins, built-ins-win invariant for `h`, ex
  parser routing `:test-ex` to plugin via `command_execute`,
  built-ins-win invariant for `:q`.

### Tests

- `cyrius test` — 11 test files (was 9) including new
  `trailing_ws.tcyr`; all PASS.
- Driver/dispatch summary: 20 PASS (was 19).
- `tests/cli_smoke.sh` 118/118, `integration_smoke.py` PASS,
  `cyrius fuzz` 3/3 PASS, `cyrius lint` 0 warnings.

### Notes

- **No cyrius toolchain bump.** Pin stays at 5.9.13.
- **All six hooks now have fire-points.** ABI is functionally
  complete per the v1.3.4 ADR 0003 §3 surface. v1.3.6 plan: ADR
  0004 freezes the ABI based on what 1.3.5 surfaced. v1.4.0:
  cyim-lsp builds against the frozen contract.
- **trailing_ws is inline, not external.** Promoting to a
  separate `cyim-trailing-whitespace` repo waits for: (a) the
  ABI freeze (1.3.6), and (b) `cyrius.cyml [plugins.<name>]`
  parsing in upstream cyrius.
- **Render-side inline paint of diags deferred.** v1.3.5
  populates `plugin_last_diags()` per frame but doesn't paint
  diag markers in the buffer view. cyim-lsp at v1.4.0 will land
  the visual surface.

### Binary

- `build/cyim` — DCE build size: **899,488 B** (+4,592 B over
  v1.3.4's 894,896 B). Trailing_ws plugin (~700 B) + 4 fire-
  point integrations (~3 KB across render.cyr / mode.cyr /
  command.cyr) + diag record helpers (~700 B). All four
  previously-DCE'd register/lookup/collect helpers now have
  active call sites and are linked in.

## [1.3.4] — 2026-05-06

Patch release — **plugin ABI scaffold** per [ADR 0003](docs/adr/0003-cyrius-plugin-system.md).
cyim is now plugin-ready: hook registries, register/fire/lookup
helpers, and post_save / post_change fire-points are wired into
cyim's core dispatch. No external plugin yet; the scaffold compiles
cleanly into the binary and exercises end-to-end via a new
`tests/plugin.tcyr` (27 assertions across 8 groups). The four
non-wired hooks (status_segment, normal_key, ex_command,
diagnostic_provider) have register / lookup / collect helpers in
place but no fire-point — those wire up in v1.3.5+ when a real
plugin (cyim-lsp at v1.4.0) surfaces what each hook needs.

The ABI surface is **provisional**, not frozen. ADR 0004 (planned
1.3.5+) freezes it after the first real consumer (cyim-lsp) drives
the design choices.

### Added

- **`src/plugin.cyr`** — 6-hook registry + register/fire/lookup/
  collect API per ADR 0003 §2. 230 lines. Hook types:
  `post_save_hook`, `post_change_hook`, `status_segment`,
  `normal_key`, `ex_command`, `diagnostic_provider`. Lazy-init
  via `plugin_init()` (idempotent). Keyed hooks store 24 B
  records `{key/name_ptr, len, fp}`; simple hooks store fp
  directly as i64.
- **`plugin_init()`** call in `src/main.cyr:main()` after
  `args_init()`, before any cyim setup.
- **`_plugin_fire_post_save(s, path)`** wired into `_cmd_w` after
  `editor_set_modified(s, 0)` in `src/command.cyr`. Fires for
  every successful `:w` / `:wq` / `:e <new-path>` save.
- **`_plugin_fire_post_change(s)`** wired into `editor_step` in
  `src/driver.cyr`. Fires only when `buf_version` increments
  during the step — non-mutating presses (motions, mode toggles)
  don't trigger.
- **`tests/plugin.tcyr`** (160 lines) — registers per-hook
  counter callbacks, drives editor sequences, asserts hooks
  fired (or didn't, for non-mutating cases). 27 assertions
  covering: registry init, registration append, post_change on
  insert, post_change quiet on motion, post_save arg threading,
  keyed lookup hit/miss, status_segment collection
  ("TEST" → 4 bytes appended), diagnostic provider walk,
  `plugin_init` idempotence.
- **`docs/architecture/001-plugin-system.md`** — first entry in
  the architecture series; documents ABI invariants, storage
  shape, fire-point semantics, post_change firing rule
  (`buf_version` delta), trust model, hook expansion policy.

### Changed

- **8 test files (`tests/{visual,buflist,dot,insert,command,search,window,undo}.tcyr`)
  + 1 fuzz file (`fuzz/driver.fcyr`)** added
  `include "src/plugin.cyr"` immediately before
  `include "src/command.cyr"`. Cyrius is single-pass; the
  fire-point references in command.cyr need plugin.cyr's
  function definitions to come earlier in the translation unit.
  Existing test assertions and fuzz invariants unchanged. (CI's
  `cyrius fuzz` gate caught driver.fcyr after the .tcyr fixes
  landed; same root cause, same one-line fix.)
- `src/driver.cyr:editor_step` captures `buf_version` pre-dispatch
  and compares post-apply for the post_change firing decision.
  Pure addition — no existing dispatch behaviour changed.

### Tests

- `tests/plugin.tcyr` — new file, 27 assertions all PASS.
- `cyrius test` — 9 test files (was 8) including the new
  plugin.tcyr; all PASS.
- Driver smoke (`run_*` bench / dispatch test): 19 PASS (was 18).
- `tests/cli_smoke.sh` 118/118 unchanged. `integration_smoke.py`
  PASS unchanged. `cyrius lint` 0 warnings.

### Notes

- **No cyrius toolchain bump.** Pin stays at 5.9.13 (set in
  v1.3.3).
- **No external plugin in this release.** v1.3.5 plan: trailing-
  whitespace POC plugin to prove the ABI end-to-end (validates
  status_segment + diagnostic_provider hooks). v1.3.6 plan: ADR
  0004 freezes the ABI surface based on what 1.3.5 needed.
  v1.4.0: cyim-lsp as the first non-trivial plugin.
- **Refusal §0 unchanged.** A Cyrius plugin is AOT-compiled and
  treated identically to cyim's own code — not an embedded
  scripting language. The cyim binary still has no interpreter,
  no eval, no plugin VM.

### Binary

- `build/cyim` — DCE build size: **894,896 B** (+4,544 B over
  v1.3.3's 890,352 B). Plugin scaffold (`src/plugin.cyr`) +
  fire-point wiring (~30 LOC across `command.cyr` and
  `driver.cyr`) accounts for the delta. The four non-wired
  hooks' register/lookup/collect helpers are linked but
  DCE-stripped until a plugin uses them.

## [1.3.3] — 2026-05-06

Patch release — **BUG-001 closed**. Cyrius toolchain bump
5.9.2 → 5.9.13 picks up the upstream `args_init()` fix that landed
in cyrius 5.9.5 (heap-backed 2 MB buffer, replacing the
4 KB stack buffer that silently truncated argv reads). cyim's
`_cli_args_reload_big()` workaround retires; the integration
smoke regression for BUG-001 stays in place as a guard.

The retirement is purely a code-removal cut on cyim's side: one
function deleted from `src/cli.cyr` (with its `_CLI_ARGS_BIG_CAP`
global and explanatory comment block), one call site removed
from `src/main.cyr`. No behavioral change for end users — the
`>4064 B <new>` argv path was already working against the
workaround; now it works against the upstream fix directly.

### Changed

- **Cyrius toolchain pin**: `5.9.2` → `5.9.13` in `cyrius.cyml
  [package].cyrius`. Picks up cyrius 5.9.5's `args_init()` fix
  + 5.9.6's `dir_list` use-after-free fix in
  `lib/fs.cyr` (incidental — cyim doesn't consume `dir_list`,
  DCE-stripped). Re-vendored `lib/args.cyr` and `lib/fs.cyr`
  from the new toolchain.

### Removed

- **`_cli_args_reload_big()`** in `src/cli.cyr` (15-line function
  + `_CLI_ARGS_BIG_CAP` global + 19-line BUG-001 comment block).
  Replaced unconditional 2 MB heap re-read of `/proc/self/cmdline`
  with reliance on cyrius 5.9.5+'s upstream-correct `args_init()`.
- **Workaround call site** in `src/main.cyr:239`:
  `_cli_args_reload_big();` line removed.

### Closed

- **BUG-001** (filed 2026-04-25, worked around 2026-04-26, fixed
  upstream 2026-05-06). Resolution lineage tracked in
  `docs/development/roadmap.md` § Closed Bugs and the archived
  upstream issue file at
  `docs/development/issues/archive/2026-05-06-cyrius-args-init-4kb-cap.md`.

### Tests

- All gates green against 5.9.13 with workaround removed: cyrius
  test 130/130, cli_smoke 118/118, integration smoke (BUG-001
  regression row included) PASS, cyrius lint 0 warnings.
- BUG-001 verified retired against three argv sizes — 4063 B,
  8 KB, 64 KB — all `cyim --replace` invocations succeed
  cleanly without the workaround helper.

### Notes

- **No 1.3.x roadmap items pending after this cut.** Pre-1.4.0
  slate: 1.3.4 plugin ABI scaffold (cyim-side hook plumbing per
  ADR 0003), 1.3.5 trailing-whitespace POC plugin (proves the
  ABI end-to-end), 1.3.6 ABI freeze in ADR 0004. v1.4.0 ships
  cyim-lsp as the first real plugin against the frozen ABI.

### Binary

- `build/cyim` — DCE build size: **890,352 B** (−4,400 B from
  v1.3.2's 894,752 B). The retirement saved ~600 B of
  `_cli_args_reload_big()` machinery; the rest is downstream
  benefit from cyrius 5.9.3-5.9.13 stdlib improvements (regex
  + niyama paths got tightened internally; cyim consumes them
  unchanged).

## [1.3.2] — 2026-05-06

Patch release — fuzzy substitute precision + `--fuzzy-edits=<n>`
modifier + closeout. Three things in one cut:

1. **Tight fuzzy match-end recovery.** v1.3.1 used `hit + plen` as
   the substitute span, which over-ate on deletion edits (the
   `fo` example consumed the trailing `\n` and merged lines) and
   under-ate on insertion edits. v1.3.2 walks candidate end
   positions in `[hit + max(0, plen - max_edits), hit + plen +
   max_edits]`, picks the one with minimum Levenshtein distance,
   tie-breaks by smallest L. Newline preservation: `fo` matched
   against pattern `foo` now picks L=2 (insertion edit, span
   doesn't cross `\n`) instead of L=3.
2. **`--fuzzy-edits=<n>` modifier** on the six pattern verbs.
   Currently `0` (exact-fuzzy), `1`, `2` (= niyama default) are
   most useful; niyama's max is bounded by the engine's k slot.
   Reject if paired with a non-fuzzy `--regex=` (parser-level,
   exit 2). The encoding stores `k+1` in `RegexOpts +8` so `k=0`
   is distinguishable from "user didn't set --fuzzy-edits".
3. **Closeout pass per CLAUDE.md.** Dead code audit, lint,
   security re-scan, doc sync. No structural changes — current
   dead-code floor is stable stdlib auto-prepend that DCE strips
   from the binary. Cyim source has a handful of unreferenced
   helpers (`tty_cursor_hide`, `editor_drive`, `motion_file_start`,
   `buf_cap`/`buf_gap`, etc.) — DCE'd out, not refactored speculatively.

### Added

- **`--fuzzy-edits=<n>`** modifier on `--grep`, `--grepfiles`,
  `--replace`, `--replace-all`, `--replace-files`,
  `--replace-files-all`. Threaded through six dispatchers + four
  `run_*` functions + `RegexOpts +8` slot (encoded as k+1) to
  `niyama_fuzzy_compile_opts(pat, k, 0)`. Default unchanged
  (niyama's `FUZZY_DEFAULT_K=2`).
- **`_fuzzy_span_end`** helper in `src/cli.cyr` — post-match
  candidate-length walk using `niyama_fuzzy_distance` for scoring.
  Cost: O(2k+1) substring materialisations per match, each
  driving an O(plen × candidate_len) DP inside niyama. Negligible
  at default k for typical patterns.
- **`Matcher` +32 slot** holds `max_edits` (effective k after
  `--fuzzy-edits` resolution; 2 if unset). `_matcher_max_edits(m)`
  accessor. Read by `_fuzzy_span_end` for the candidate window.
- **`Matcher` struct grew 32B → 40B.** Literal matchers leave the
  new slot zero. Negligible per-call cost.
- **Per-verb `--fuzzy-edits` validation**: parser rejects
  `--fuzzy-edits` without `--regex=fuzzy` (exit 2 + verb-prefixed
  message). Duplicate `--fuzzy-edits=` flags refused (exit 2).

### Changed

- **Behaviour change for fuzzy substitute on tied distances.**
  When two candidate spans achieve the same Levenshtein distance,
  v1.3.2 picks the smaller L (don't eat extra source bytes). For
  inputs where v1.3.1 collapsed `fop` to `X` (plen=3 approximation),
  v1.3.2 leaves the trailing byte: `fop` → `Xp`. Documented in
  `--help`'s flavor table; `cli_smoke.sh` case 87 updated.
- `_cli_substitute_regex` signature gained `max_edits` parameter
  (between `plen` and `new`). Internal-only; no consumer impact.
- `--help` flavor-table fuzzy row replaces v1.3.1's
  "imperfect for insert/delete" caveat with the v1.3.2 tight-span
  semantics. New `--fuzzy-edits=<n>` row added below.

### Tests

- `tests/cli_smoke.sh` — 4 new fuzzy cases (87b–87d): `--fuzzy-edits=0`
  forces exact-only fuzzy (proves k=0 distinguishes from "unset");
  `--fuzzy-edits` rejected without `--regex=fuzzy`; duplicate
  `--fuzzy-edits` refused. Case 87 updated to assert the new tight
  span (`fop` → `Xp`, was `X`). Suite total: 118 assertions (was 114).

### Notes

- **BUG-001 still unfixed upstream.** cyrius 5.9.2's `lib/args.cyr`
  still has `var buf[4096]` in `args_init()`. cyim's
  `_cli_args_reload_big()` workaround stays. Re-checked at v1.3.2
  closeout; will retire once cyrius patches.
- **Backreferences (`\1`)** still deferred per niyama's long-term
  security-against-misuse plan. Unchanged from v1.3.0/1.3.1.
- **No cyrius toolchain bump.** Pin stays at 5.9.2 (set in v1.3.0).
- **LSP client (v1.4.0) promoted from demand-gated.** cyrius-lsp
  is stable in the toolchain (`programs/cyrius-lsp.cyr`); cyim-side
  client lands as v1.4.0 — own milestone, not a 1.3.x patch.

### Binary

- `build/cyim` — DCE build size: **894,752 B** (+5,624 B over
  v1.3.1's 889,128 B). The fuzzy-edits parser arm × 6 dispatchers
  + the `_fuzzy_span_end` helper + `_regex_opts_set_fuzzy_edits` +
  the threading through 4 `run_*` functions account for the delta.
  niyama_fuzzy + unicode tables already linked.

## [1.3.1] — 2026-05-06

Minor release — `--regex=fuzzy` (Levenshtein) now ships across all six
pattern verbs. Closes the v1.3.0 deferral. niyama_fuzzy lacks the
`_search_at` and `_group_end` ABI the other engines expose; cyim
fakes them: `_search_at` via cstring-pointer arithmetic
(`niyama_fuzzy_search` reads NUL-terminated, so `s + from` is
equivalent to "start at offset"), and `_group_end` via the
compile-time pattern length stored in the `Matcher` struct's new
+24 slot. The plen approximation is exact for substitution edits
(matched span == pattern length) but imperfect for insertion /
deletion edits within `max_edits` — the substitute path eats
exactly `plen` source bytes regardless of whether the actual
matched span is `plen ± k`. Surfaced in `cyim --help`. Per the
plan: ship the intended scope; tighten in a follow-up if the
imperfection bites.

Default `max_edits = 2` (niyama's `FUZZY_DEFAULT_K`). No knob to
tune it on cyim's side yet — that lands when surface demand shows.

### Added

- **`--regex=fuzzy`** wiring across `--grep`, `--grepfiles`,
  `--replace`, `--replace-all`, `--replace-files`,
  `--replace-files-all`. New arms in `_matcher_regex`,
  `_re_search_at`, `_re_search`. `_flavor_validate` no longer
  rejects FLAVOR_FUZZY.
- **`Matcher` +24 slot** holds `plen` (compile-time pattern
  length). `_matcher_plen(m)` accessor. Used by FLAVOR_FUZZY's
  span approximation in `_cli_count_matches_m` and
  `_cli_substitute_regex` (both now compute `span_end =
  hit + plen` for fuzzy, clamped to slen; other flavors stay on
  exact `_re_group_end`).
- **`Matcher` struct grew 24B → 32B.** Literal matchers leave +24
  zeroed; regex matchers store plen there. Negligible per-call
  cost.
- **`--help` flavor table** updated: fuzzy row replaces the
  v1.3.0 "planned for v1.3.1" placeholder with shipping
  semantics + the substitute-imperfection caveat in plain
  English.

### Changed

- `_cli_substitute_regex` signature gained `plen` parameter
  (between `nfa` and `new`). Internal-only; no consumer impact.
- `_flavor_validate` unknown-flavor message reordered alphabetic
  (`bre, ere, fuzzy, pcre, re2, vim`) and dropped the
  `fuzzy: v1.3.1` parenthetical (fuzzy is now in the supported
  list).

### Tests

- `tests/cli_smoke.sh` — 6 new fuzzy cases (case 85 reused from
  v1.3.0's deferred-diagnostic slot, repurposed for exact-match;
  cases 85–90 cover single-edit substitution match, beyond-distance
  rejection, substitute-path roundtrip, count-path via
  `--expect-1`, multi-file `--grepfiles`, `--context=N`
  composition). Suite total: 114 assertions (was 103). Deletion-
  edit corner cases NOT asserted because their precise output is
  part of the documented "tighten later" surface.

### Binary

- `build/cyim` — DCE build size: **889,128 B** (+720 B over
  v1.3.0's 888,408 B). The fuzzy compile arm + the cstring-offset
  pseudo-`_search_at` + the plen-approximation `_group_end`
  inline at two call sites + the expanded `--help` flavor table
  (fuzzy row plus the substitute-imperfection caveat). Total
  <1 KB of new code; niyama_fuzzy + unicode tables already linked
  in v1.3.0.

### Notes

- **Substitute imperfection — known and bounded.** For deletion
  edits ("foo" pattern matched against "fo" at distance 1), the
  plen=3 span eats one extra byte past the actual match — which
  in practice can consume the `\n` and merge lines. For insertion
  edits ("foo" matched against "fooo"), the plen=3 span leaves
  one byte of the match in place. The bound is `± max_edits`
  bytes per match. To tighten: implement a post-match span search
  (binary-walk via repeated `niyama_fuzzy_match` calls on
  candidate substring lengths), OR get niyama to expose the
  internal `end_pos_buf` it already computes during search. The
  latter is the upstream fix; the former is the cyim-side
  workaround if niyama's ABI stays frozen.
- **Backreferences (`\1`)** still deferred per niyama's long-term
  security-against-misuse plan — unchanged from v1.3.0.

## [1.3.0] — 2026-05-06

Minor release — `--regex=<flavor>` now accepts four additional
engines (`bre`, `re2`, `pcre`, `vim`) via niyama 1.0.1, which folded
into cyrius stdlib at 5.9.0 per niyama's ADR 0011 fold trigger. cyim
consumes the fold via the documented sandhi pattern: `lib/niyama.cyr`
is pulled by explicit `include` in `src/main.cyr` rather than
`[deps].stdlib` auto-prepend (keeps consumers under the 2 MB
preprocess_out cap that motivated opt-in fold inclusion at cyrius
5.8.65). The ERE engine (cyrius stdlib Pike NFA) is unchanged and
remains the default ERE flavor.

`fuzzy` is recognized at the parser level but rejected with a
`v1.3.1` diagnostic — niyama_fuzzy lacks `_search_at`, so iterating
over multiple matches needs a wrapper layer that lands in v1.3.1.
Backreferences (`\1`-style) are deferred per niyama's long-term
security-against-misuse plan; not yet supported in any v1.3.0
flavor. Both caveats surfaced in `cyim --help` next to the flavor
table so script authors see them before hitting the engine.

### Added

- **`--regex=bre`** — POSIX-BRE via `niyama_bre_compile` /
  `_search_at` / `_group_end`. `\+` and `\?` quantifiers are GNU
  extensions, not POSIX-BRE — use `[c][c]*` or `\{1,\}` for
  one-or-more.
- **`--regex=re2`** — Google RE2 (`niyama_re2_*`); linear-time, no
  backreferences by design.
- **`--regex=pcre`** — PCRE-style (`niyama_pcre_*`); `\d`, `\w`,
  lookaround supported. No backreferences yet (deferred per niyama
  v1).
- **`--regex=vim`** — vim-regex flavor (`niyama_vim_*`); supports
  `\v` very-magic and `\V` very-nomagic mode prefixes. Default is
  vim's "magic" mode.
- **`niyama` stdlib fold** — `lib/niyama.cyr` (vendored
  byte-identical at cyrius 5.9.0) wired via explicit
  `include "lib/niyama.cyr"` in `src/main.cyr`. Required unicode
  normalization tables (`unicode/normalize`, `unicode/_normalize_data`,
  + categories/casefold) added to `[deps].stdlib` per the v5.8.49
  subdir-nested-stdlib resolution rule (`"unicode/<file>"` →
  `lib/unicode/<file>.cyr`).
- **Per-flavor dispatch helpers** (`_re_search_at`, `_re_search`,
  `_re_group_end`) in `src/cli.cyr` — single source of truth for
  engine selection so future flavor additions touch one site
  instead of every hot-path call.
- **`_flavor_validate` parser helper** — central rejection arm for
  unknown / deferred flavors. Each of the six pattern verbs
  (`--grep`, `--grepfiles`, `--replace`, `--replace-all`,
  `--replace-files`, `--replace-files-all`) now emits a uniform
  supported-list message naming all four shipping flavors plus the
  `fuzzy: v1.3.1` deferred note.
- **`_help_line` runtime-strlen helper** in `src/main.cyr` — the
  flavor-table rows in `--help` use `strlen()` instead of
  hand-counted byte literals so future caveats can edit text
  without re-counting.

### Changed

- `Matcher` struct's `+16` slot now stores the regex flavor (was
  unused for `MATCHER_REGEX` in v1.2.0). Hot-path helpers read it
  via the new `_matcher_flavor(m)` accessor.
- `_cli_substitute_regex` signature gained `flavor` parameter
  (between `src` and `nfa`). Internal-only function; no consumer
  impact.

### Tests

- `tests/cli_smoke.sh` — 10 new cases covering one end-to-end check
  per flavor on the most distinctive idiom for that engine,
  substitute-path roundtrip with flavor dispatch, count-path
  flavor dispatch via `--expect-1`, fuzzy-deferred gate (asserts
  the diagnostic includes "v1.3.1"), and a multi-file × cross-engine
  composition. Suite total: 103 assertions (was 84).
- Existing case 64 ("`--regex=pcre` unknown flavor") repurposed to
  `--regex=foobar` since `pcre` is now a real flavor; the parser
  arm stays exercised.

### Binary

- `build/cyim` — DCE build size: **888,408 B** (+518,640 B over
  v1.2.2's 369,768 B). The bulk is the niyama dist (~6.6 KLOC of
  engine code) plus the unicode normalization tables it pulls in
  even though fuzzy isn't exposed yet (niyama is one concatenated
  artifact). The flat 4-engine dispatch in `src/cli.cyr` adds
  <2 KB; everything else is folded library + unicode data. Future
  fuzzy expansion in v1.3.1 should add ~0 incremental binary cost
  (engine + tables already linked).

### Notes

- **Cyrius toolchain pin: `5.9.1` → `5.9.2`.** Required to unblock
  CI: cyrius 5.9.1's release tarball was missing the
  `lib/unicode/*.cyr` files cyim's `[deps].stdlib` resolves through
  v5.8.49 subdir-nested-stdlib syntax (`"unicode/<file>"` →
  `lib/unicode/<file>.cyr`). Local dev builds compiled fine because
  `~/.cyrius/lib/unicode/` was already present from a prior install;
  CI's clean install-from-tarball hit the gap on `cyrius deps`.
  Upstream packaging fixed in 5.9.2 — the tarball now includes the
  full `lib/unicode/` directory. Binary is byte-identical between
  5.9.1 and 5.9.2 builds (no codegen drift).
- niyama is consumed via the 5.9.x stdlib fold, not as an external
  dep — no `[deps.niyama]` block.

## [1.2.2] — 2026-05-06

Patch release — Cyrius toolchain bump 5.7.23 → 5.9.1, plus a
version-string cleanup so `cyim --version` can never silently drift
again. The `regex_*` ABI cyim consumes (`regex_compile`,
`regex_search`, `regex_search_at`, `regex_group_start`,
`regex_group_end`) is unchanged across the bump. niyama 1.0.1's
fold trigger fired at cyrius 5.9.0 so `lib/niyama.cyr` is now
vendored stdlib alongside `lib/regex.cyr` — wiring the additional
flavors (`bre`/`re2`/`pcre`/`fuzzy`/`vim`) into `--regex=<flavor>`
is queued as a v1.3.0 followup.

### Changed

- **Cyrius toolchain pin**: `5.7.23` → `5.9.1` in `cyrius.cyml
  [package].cyrius`. All tests, lint, and CLI/integration smokes
  pass byte-identically against the new toolchain.

### Added

- **`src/version_str.cyr`** (auto-generated) — single source of
  truth for the `cyim --version` literal and its byte length.
  `src/main.cyr`'s `print_version` reads `_VERSION_STR_CYIM` /
  `_VERSION_LEN_CYIM` instead of hardcoded literals.
- **`scripts/version-bump.sh`** — single entrypoint for version
  bumps. Writes `VERSION`, regenerates `src/version_str.cyr`
  unconditionally (idempotent under same-version invocation per
  the cyrius pattern), and inserts the `## [X.Y.Z]` CHANGELOG
  header after `## [Unreleased]`. Mirrors cyrius's own
  `scripts/version-bump.sh` + `src/version_str.cyr` pattern.

### Fixed

- **`cyim --version` no longer drifts on toolchain-only bumps.**
  v1.2.2 originally shipped with `print_version` still emitting
  `cyim 1.2.1` because the literal was hardcoded into
  `src/main.cyr` and the version-sync checklist
  (`VERSION` / `cyrius.cyml` / `CHANGELOG` header) didn't list a
  fourth surface; CI's version-sync gate caught it. Cleanup
  centralises the literal into the auto-generated
  `src/version_str.cyr`. CLAUDE.md's Work Loop step 7 + Closeout
  step 10 now point at `scripts/version-bump.sh` instead of
  enumerating the surfaces.

### Binary

- `build/cyim` — DCE build size: **369,768 B** (+13,344 B over
  1.2.1's 356,424 B). +13,264 B is stdlib drift between cyrius
  5.7.23 and 5.9.1; +80 B is the version-string cleanup (the
  literal moves from `src/main.cyr` into the new auto-generated
  `src/version_str.cyr` — same string content, slightly larger
  encoding once the include + var declarations land).

### Notes

- `cyrius audit` is broken in 5.9.1 install (`/home/macro/.cyrius/bin/check.sh`
  missing); individual gates (`build`, `test`, `fmt`, `lint`) all
  green, so this is an upstream packaging issue, not a cyim
  problem. Tracked for the next toolchain pickup.

## [1.2.1] — 2026-04-28

Patch release — two interactive-mode bugs surfaced once cyim got real
hands-on use after the 1.2.0 push. Both predated 1.2.0 but were latent
because the agent-drive surface (which dominates testing) doesn't go
through the TTY read path.

### Fixed

- **Enter key in INSERT mode now splits the line** (was: inserted CR
  byte 13 verbatim). Terminals send CR (byte 13) for the Enter key in
  raw mode; the pre-1.2.1 INSERT-mode dispatch had no special case so
  CR fell through to `ACT_INSERT_LITERAL` and was stuffed into the
  buffer as-is — rendering as nothing or `^M` and not actually
  splitting the line. v1.2.1 adds `ACT_INSERT_NEWLINE` (in
  `src/mode.cyr` and `src/insert.cyr`) and special-cases both
  `KEY_ENTER` (13/CR) and `KEY_LF` (10/LF) in INSERT mode to translate
  to a real LF (byte 10) insert. Verified by `dispatch.tcyr` and the
  `iAB<CR>CD<Esc>` end-to-end case in `dot.tcyr`.
- **Arrow keys in interactive mode now move the cursor instead of
  triggering destructive NORMAL-mode commands.** Pre-1.2.1 the TTY
  driver read 1 byte per syscall, so the 3-byte CSI escape sequence
  (e.g. arrow up = `ESC [ A`) got dispatched a byte at a time: ESC
  exited INSERT to NORMAL, `[` was unmapped, and `A`/`B`/`C`/`D`
  triggered vim's `A`/`B`/`C`/`D` (append-end-of-line, word-back,
  change-end-of-line, delete-end-of-line) — destructive in every
  direction. Fix: new `editor_feed(s, buf, len)` in `src/driver.cyr`
  scans the read buffer for `ESC [ <final>` CSI sequences and
  dispatches `ACT_MOVE_*` directly via `motion_apply` (consuming 3
  bytes per hit); `run_editor` and `run_headless` in `src/main.cyr`
  switched from a 1-byte read to an 8-byte read + `editor_feed`.
  Bare ESC stays an immediate mode-exit (dispatch unchanged).
  Limitation: if a CSI sequence is split across reads (rare on modern
  terminals; can happen on slow serial), the leading ESC dispatches
  alone — acceptable degenerate case; closes with a 1-byte
  look-ahead buffer in a follow-up. Verified by 6 new cases in
  `dot.tcyr` (`editor_feed: CSI arrow sequences move cursor without
  mode toggle`, `editor_feed: arrow keys work in INSERT mode without
  exiting`, `editor_feed: bare ESC still exits INSERT immediately`,
  `editor_feed: unknown CSI final byte gets swallowed`, plus the
  Enter-key end-to-end).

### Added

- `ACT_INSERT_NEWLINE` action constant in `src/mode.cyr`; `insert_newline(s)`
  helper in `src/insert.cyr`; `editor_feed(s, buf, len)` driver-side
  multi-byte processor in `src/driver.cyr`.

### Changed

- `src/main.cyr` `run_editor` and `run_headless` TTY read loops switched
  from a 1-byte to an 8-byte read buffer + `editor_feed` dispatch.
  Modern terminals deliver entire CSI sequences in one TTY frame, so
  the 8-byte buffer captures arrow / function / mouse codes as a unit.

### Tests

- `tests/dispatch.tcyr` — added `INSERT: Enter / LF -> INSERT_NEWLINE`
  group: asserts both `KEY_ENTER` (13/CR) and `KEY_LF` (10/LF) return
  `ACT_INSERT_NEWLINE` in INSERT mode and don't change mode.
- `tests/dot.tcyr` — added 5 driver-side groups: CSI arrow sequences
  in NORMAL move cursor without mode toggle (down/up/right/left);
  arrows in INSERT move cursor without exiting INSERT; bare ESC still
  exits INSERT immediately (regression guard); unknown CSI final byte
  gets swallowed (no destructive fallback); end-to-end Enter-key
  drive (`iAB<CR>CD<Esc>` produces `AB\nCD`).

### Binary

- `build/cyim` — DCE build size: **356,424 B** (+1,168 B over 1.2.0
  for `editor_feed` plus the 8-byte read buffer in main.cyr; v1.2.0
  was 355,256 B).

## [1.2.0] — 2026-04-28

Minor release — closes the v1.1.x grep-surface bundle by landing the
`--regex=<flavor>` modifier on the four pattern verbs (`--grep`,
`--grepfiles`, `--replace`, `--replace-all`) and the two file-sourced
variants (`--replace-files`, `--replace-files-all`). The upstream gate
lifted: cyrius 5.7.23 ships a Thompson NFA / Pike matcher in
`lib/regex.cyr` (engine landed at v5.7.18) alongside the original glob
helpers. cyim consumes the `regex_*` ABI directly.

Default behavior is unchanged — pattern verbs without `--regex=` still
treat the pattern as a literal substring (back-compat regression-guarded
by case 62 in `tests/cli_smoke.sh`). Adding `--regex=ere` switches to
the engine.

The internal shape is set up for future engines and future per-engine
options without rewrite — see ADR 0002 for the extensibility decision.
Additional engines (`bre`, `re2`, `pcre`, `fuzzy`, `vim`) will ship via
the [`niyama`](https://github.com/MacCracken/niyama) standalone Cyrius
lib (sandhi-pattern lifecycle: out-of-tree → 1.0.0 → foldable into
cyrius stdlib once consumer count earns it).

Also: cyrius toolchain pin bumped 5.7.13 → 5.7.23.

### Added

- `--regex=<flavor>` modifier on `--grep`, `--grepfiles`, `--replace`,
  `--replace-all`, `--replace-files`, and `--replace-files-all`.
  Today's only valid flavor: `ere` (cyrius stdlib `lib/regex.cyr`
  Pike NFA — POSIX-ERE-ish: char classes `\d`/`\w`/`\s`/`\b`,
  alternation `|`, groups `()`, quantifiers `* + ? {n,m}`, lazy
  quantifiers, anchors `^ $`). Default stays literal substring
  (no `--regex=` = back-compat byte-for-byte).
- Cyrius stdlib `regex` added to `cyrius.cyml [deps].stdlib`. DCE
  trims unreferenced regex symbols when `--regex=` is unused.
- `RegexOpts` struct (`src/cli.cyr`) — heap-allocated, 24 B, with
  reserved 8-byte slots for future per-engine flags (icase,
  multiline, dotall, ungreedy, etc.). Threaded through all six
  affected verbs so adding options later is a struct-field add,
  not a signature-change rewrite. See ADR 0002.
- `Matcher` struct (`src/cli.cyr`) — 24 B abstraction over
  literal-vs-regex hit detection. `_matcher_literal()` /
  `_matcher_regex()` constructors, `_matcher_kind()` /
  `_matcher_needle()` / `_matcher_nfa()` / `_matcher_nlen()`
  accessors. Per-call dispatch is a one-bit branch on kind;
  engine selection happens at compile time in `_matcher_regex()`.
- `_cli_count_matches_m(b, m)` and `_cli_substitute_m(src, m, new, mode)`
  matcher-dispatching variants of the existing literal helpers.
  Literal path delegates byte-for-byte to the v1.1.x functions —
  zero-regression guarantee for callers without `--regex=`.
  Regex path materializes the buffer once and walks
  `regex_search_at` iteratively (zero-width matches advance by 1
  byte per the standard regex idiom).
- `_cli_substitute_regex(src, nfa, new, mode)` — the regex
  substitution kernel, separate from the literal byte-by-byte
  loop so each can stay readable in isolation.
- ADR `docs/adr/0002-regex-extensibility-shape.md` — records the
  three load-bearing choices: surface form (`--regex=<flavor>`,
  not bare `--regex`), internal threading (`RegexOpts` struct, not
  primitive `flavor_id`), and naming convention (`FLAVOR_LITERAL =
  0`, flavors `>= 1`).

### Changed

- `_cli_grep_one` signature: `pattern` parameter replaced with
  `m` (Matcher). Matcher kind is hoisted before the per-line loop
  so the per-iteration cost is a single indexed compare, not a
  struct re-load. Literal path keeps the v1.1.x byte-by-byte scan
  unchanged; regex path materializes the line into a NUL-terminated
  scratch buffer per-line and calls `regex_search`. Per-line alloc
  is cheap at cyim's single-file CLI scale.
- `run_grep`, `run_grepfiles`, `run_replace`, `run_replace_files`
  signatures gain a `regex_flavor` trailing parameter (caller
  passes `FLAVOR_LITERAL` for back-compat literal path).
  `run_batch` and `run_write` are unchanged — `--batch` does not
  take `--regex=` in 1.2.0 (each pair is its own OLD/NEW;
  flavor-per-pair semantics deferred until demand surfaces).
- Six per-verb dispatch helpers extracted from `main.cyr`'s `main()`
  into `src/cli.cyr` as `_dispatch_grep` / `_dispatch_grepfiles` /
  `_dispatch_replace` / `_dispatch_replace_all` /
  `_dispatch_replace_files` / `_dispatch_replace_files_all`.
  Forced by Cyrius's per-function 64-return cap once each arm
  gained the `--regex=` parsing branches (six new returns per arm).
  No logic change — pure code motion. main.cyr now reads as a
  thin verb dispatcher.
- `cyim --help` output gains one line documenting `--regex=<flavor>`
  across the affected verbs.
- Cyrius toolchain pin bumped `5.7.13 → 5.7.23` in
  `cyrius.cyml [package].cyrius`. 5.7.23 is the first release that
  exposes the Pike NFA engine (added at v5.7.18) through the
  `regex_*` ABI: `regex_compile`, `regex_match`, `regex_search`,
  `regex_search_at`, `regex_group_start`/`_end`. No `regex_free` —
  the engine uses lazy bump-init via `_re_m_lazy_init` (compile
  once per process invocation; cyim's CLI shape suits that
  perfectly — one compile per verb call).

### Tests

- `tests/cli_smoke.sh` extended from 58 → 84 PASS assertions
  (cases 59–74 are the new v1.2.0 `--regex=` matrix):
  - 59: `--grep --regex=ere [0-9]+` digit class match.
  - 60: `--grep --regex=ere foo|qux` alternation.
  - 61: `--grep --regex=ere ^baz` anchor match.
  - 62: `--grep '[0-9]+'` (no `--regex=`) — literal-substring
    back-compat regression guard. Special chars must NOT be
    interpreted as regex when `--regex=` is absent. Exit 1
    (no match) confirms the literal path was taken.
  - 63: `--grep --regex=ere '['` invalid pattern → exit 2.
  - 64: `--grep --regex=pcre 'foo'` unknown flavor → exit 2
    (with the supported-flavor list in the error).
  - 65: `--grep --regex= 'foo'` empty flavor → exit 2.
  - 66: `--grep --regex=ere --regex=ere 'foo'` duplicate flag
    → exit 2 (mirrors the v1.1.3 dup-flag pattern).
  - 67: `--grepfiles --regex=ere '[0-9]+' f1 f2` multi-file
    regex match — `FILE:N:LINE` shape preserved.
  - 68: `--replace --regex=ere '[0-9]+' XXX FILE` unique
    digit-class substitution.
  - 69: `--replace-all --regex=ere '[0-9]+' N FILE` multi-
    occurrence digit substitution (proves the regex
    `regex_search_at` iteration loop advances correctly).
  - 70: `--replace --regex=ere '^one=' first= --expect-1 FILE`
    composes regex pattern with the count assertion (proves
    `_cli_count_matches_m` returns the regex-aware count).
  - 71: `--replace-files --regex=ere OLD_FILE NEW_FILE FILE`
    proves `--regex=` flows through the file-sourced OLD/NEW
    path. OLD file contents = `[0-9]+`; substitutes to `NUM`.
  - 72: `--replace-files-all --regex=ere` same shape, multi-
    occurrence.
  - 73: `--grep --regex=ere --context=1 ^baz FILE` composes
    `--regex` with the v1.1.4 `--context=N` modifier — pre/match/
    post emit shape unchanged.
  - 74: `--replace-all --regex=ere [0-9]+ N --wc=l FILE` composes
    `--regex` with the `--wc=l` modifier — `<lines> <file>`
    output unchanged.
- All 92 `.tcyr` test assertions still pass (no source-of-truth
  changes touched the editor-mode code paths).
- `tests/integration_smoke.py` unchanged — PTY-driven path
  doesn't touch the agent-drive verbs; 45 PASS assertions still
  green.

### Roadmap

- Additional regex engines (`bre`, `re2`, `pcre`, `fuzzy`, `vim`)
  ship via the niyama standalone Cyrius lib, foldable into stdlib
  per the sandhi v5.7.0 lifecycle once ≥2 long-horizon AGNOS-lineage
  consumers earn it. cyim's `--regex=<flavor>` parser-side
  automatically picks them up — extend the flavor-name switch in
  `_regex_flavor_id` and add a dispatch arm in `_matcher_regex`.
  No changes to the run_* signatures or the per-verb dispatch
  helpers. See `project_regex_engine_placement.md` (cross-repo
  placement decision) and ADR 0002 (cyim-side extensibility shape).
- Per-engine options (icase, multiline, dotall, ungreedy, backref
  in `--replace` NEW) extend `RegexOpts.reserved_flags` plus parser
  spelling additions. The exact spelling — separate `--regex-<name>`
  flags vs. comma-extended value `--regex=ere,icase` — is deferred
  until the second engine lands and use cases sharpen.

### Internal

- **Lint cleanup sweep across all 20 src files** to take CI from 42
  warnings to 0. Three categories of fix landed in 1.2.0:
  - **Section-header comments**: cyrius lint counts UTF-8 bytes, not
    visible characters. Box-drawing `─` (U+2500) is 3 bytes each, so
    section headers like `# ── Allocation ─────...` ran 130–200 bytes
    despite being only ~70 visible chars. Fix: trim the trailing
    `─` run, keep the leading `# ── <name>` marker. Visual section
    delineation preserved. Affects 27 lines across 12 files.
  - **Long syscall strings** (help text, error messages, usage
    strings >120 bytes): split into multiple `syscall(1, fd, "chunk", N)`
    writes at logical phrase boundaries. Cyrius has no string-
    continuation operator, so this is the canonical split shape.
    Affects 12 lines across `src/main.cyr` and `src/cli.cyr`.
  - **Multiple consecutive blank lines** at the v1.2.0 Matcher block
    insertion seam in `src/cli.cyr` line 279: collapsed to one.
- These warnings predated v1.2.0 (the box-drawing convention has been
  in cyim since M0); CI escalated lint from advisory to blocking
  after v1.1.4 shipped, surfacing them as a blocker on the v1.2.0
  push. Fixed in this release because v1.2.0 is the first one to hit
  the gate.

### Binary

- `build/cyim` — DCE build size: **355,256 B** (v1.2.0 added the
  Matcher + RegexOpts abstractions in `src/cli.cyr` plus six
  `_dispatch_<verb>` extraction functions plus the Pike NFA engine
  consumed from cyrius stdlib `lib/regex.cyr`; the lint cleanup
  added +424 B from syscall-split overhead vs the pre-cleanup
  354,832 B. v1.1.4 was 312,088 B, so +43,168 B total — the bulk
  is the engine itself, the cyim consumer code adds ~4 KB, the
  dispatch extraction is byte-neutral, the lint-cleanup syscall
  splits add ~400 B).

## [1.1.4] — 2026-04-27

Patch release — grep-surface expansion (split out of the v1.1.x bundle
ahead of the still-upstream-gated regex piece) plus a dogfood-driven
ergonomics addition. Three new agent-drive primitives:

- **`--grepfiles <pattern> <file...>`** — multi-file grep variant.
- **`--context=N`** modifier on `--grep` / `--grepfiles` — `grep -C N`-shaped
  context windows with overlap-merge and `--` group separators.
- **`--replace-files OLD_FILE NEW_FILE FILE`** (and `--replace-files-all`) —
  read OLD and NEW from file contents instead of argv. Closes the
  shell-escape friction surfaced in the v1.1.4 dogfood loop when
  splicing multi-line edits through `cyim --batch`.

Also: cyrius toolchain pin bumped 5.7.7 → 5.7.13.

### Added

- `cyim --grepfiles [--context=<n>] <pattern> <file...>` — multi-file
  variant of `--grep`. Output stays `FILE:N:LINE` (`grep -n` shape
  already disambiguates by filename, so multi-file is a natural
  extension). Exit 0 if any file matched, 1 if none, 2 on usage error,
  3 if any FILE is missing (fail-fast on first miss so callers learn
  about typos before partial output diverges). Implemented in
  `src/cli.cyr` as `run_grepfiles`, sharing `_cli_grep_one` with
  `run_grep`.
- `--context=<n>` modifier on `--grep` and `--grepfiles` — emits N
  lines before+after each match in `grep -C N` shape. Match lines stay
  `FILE:N:LINE`; context lines emit as `FILE-N-LINE` (matching
  `grep -n -C` exactly). Overlapping windows merge (no double-emit);
  non-adjacent groups within a file get a `--` separator; multi-file
  output gets a `--` between files. `--context=0` (or omitting the
  flag) preserves v1.1.0–v1.1.3 single-line-per-match output
  bytes-for-bytes. Symmetric only at first cut — asymmetric
  `--before` / `--after` deferred until demand surfaces.
- `cyim --replace-files OLD_FILE NEW_FILE FILE` (mode = REPLACE_FIRST_UNIQUE)
  and `cyim --replace-files-all OLD_FILE NEW_FILE FILE` (mode =
  REPLACE_ALL) — OLD and NEW are read from the named files (not argv).
  Modifier surface mirrors `--replace[-all]` exactly (`--wc[=l|=long]`,
  `--expect-N=<n>`, `--expect-1`); exit codes match too. Implemented
  via the new `_cli_slurp_file` helper plus a thin `run_replace_files`
  wrapper that delegates to the existing `run_replace`. Naming note:
  "files" refers to the I/O source for OLD/NEW (their content lives in
  files), **not** "replace across multiple files" — that shape can
  ship later if demand surfaces.

### Changed

- `cyim --grep` dispatch in `src/main.cyr` is now a modifier-parsing
  walk-all-argv loop (was: positional-only, no modifiers). The only
  modifier supported today is `--context=<n>`, but the parser uses the
  same duplicate-flag-guard pattern from v1.1.3 so future modifiers
  (e.g. `--regex=<flavor>` once the upstream NFA module lands) thread
  in mechanically.
- `run_grep` in `src/cli.cyr` gains a `context_n` parameter and now
  delegates to a shared `_cli_grep_one` core. `--context=0` produces
  output identical to the v1.1.3 `run_grep` byte-for-byte
  (regression-guarded by `cli_smoke.sh` case 39).
- Cyrius toolchain pin bumped `5.7.7 → 5.7.13` in
  `cyrius.cyml [package].cyrius`. 5.7.13 ships `lib/regex.cyr`, but
  the file's own header self-describes as *"Simple glob-style matching
  + literal search. Not full regex."* — this is **not** the NFA
  `re_compile` / `re_match` / `re_free` ABI the cyim plan referenced.
  The upstream gate for `--regex=<flavor>` is still in place. Roadmap
  escalates the regex piece from soft demand-gate to **hard
  pre-cyrius-5.7.x-EOL target** as a result.

### Tests

- `tests/cli_smoke.sh` extended from 35 → 58 cases (cases 33–49). New
  cases:
  - 33: `--grepfiles` two-file match (per-file `FILE:N:LINE` shape).
  - 34: `--grepfiles` no match anywhere → exit 1.
  - 35: `--grepfiles` missing FILE → exit 3 (fail-fast).
  - 36: `--grep --context=1` emits pre/match/post with `-` / `:`
    separators per `grep -n -C` shape.
  - 37: `--context=2` overlapping-window merge — no `--` between
    adjacent matches.
  - 38: `--context=1` non-adjacent groups → `--` separator present.
  - 39: `--context=0` produces output identical to no-flag (back-compat
    regression guard).
  - 40: `--context=<non-int>` → exit 2.
  - 41: duplicate `--context=` refused (mirrors v1.1.3 dup-flag pattern).
  - 42: `--grepfiles --context=N` → `--` between files (matches
    `grep -n -C N` cross-file behavior).
  - 43: `--replace-files` round-trips multi-line OLD/NEW through file
    paths.
  - 44: `--replace-files` empty OLD_FILE → exit 2.
  - 45: `--replace-files` missing OLD_FILE → exit 3.
  - 46: `--replace-files` non-unique OLD without `-all` → exit 5
    (delegates to `run_replace`).
  - 47: `--replace-files-all` succeeds where 46 fails.
  - 48: `--replace-files --expect-1` count mismatch → exit 6, FILE
    untouched (atomicity guard).
  - 49: `--replace-files --wc=l` prints `<lines> <file>` to stdout.
- All 92 `.tcyr` test assertions still pass (no source-of-truth
  changes; the `_cli_grep_one` refactor is behavior-preserving when
  `context_n=0`).
- `tests/integration_smoke.py` unchanged (PTY-driven path doesn't
  touch the new verbs); 45 PASS assertions still green.

### Roadmap

- The `--regex=<flavor>` modifier (the third leg of the original
  bundled grep-surface expansion) escalated from soft demand-gate to
  **hard pre-cyrius-5.7.x-EOL target** after the 5.7.13 review. The
  cyrius stdlib must ship the NFA `re_compile` / `re_match` /
  `re_free` ABI inside the 5.7.x series, not slip to 5.8.x or 6.x.
  When it lands, the cyim consumer side is mechanical — the v1.1.4
  parser already threads `--context=N` through the duplicate-flag-guard
  machinery, so adding `--regex=` on top is one more arm.

### Binary

- `build/cyim` (DCE): **312,088 B** (v1.1.3 was 300,640 B; +11,448 B
  for the line-index + ring-merge context implementation, the
  `--grepfiles` dispatch + `run_grepfiles`, the `--replace-files[-all]`
  dispatch + `_cli_slurp_file` + `run_replace_files`, and the
  associated `--help` text).

## [1.1.3] — 2026-04-26

Patch release — agent-drive paper cuts: silent last-wins on duplicate
modifier flags is replaced with explicit refusal (exit 2), and the
`cyim --help` description for `--grep` now states its matching flavor
("literal substring, not regex"). Both surfaced in the dogfood loop as
"two cyim observations to confirm next sweep" — neither was a bug, but
both made the surface ambiguous to a caller who couldn't be expected to
read source.

### Changed

- `cyim --help`: the `--grep <pattern> <file>` line now reads
  `(read-only; literal substring, not regex; emit FILE:N:LINE)`.
  Prior text didn't surface the matching flavor, so a caller reaching
  for `--grep '^foo'` might reasonably (but wrongly) expect a regex
  anchor instead of a literal `^` byte. The matching code itself is
  unchanged — `_cli_match_at` in `src/cli.cyr` was always pure
  byte-compare; the gap was documentation, not behavior.

### Fixed

- **Duplicate modifier flags now refused with exit 2** (was: silent
  last-wins). Modifier flags occupy single scalar slots in the parser:
  passing the same flag twice — or two flags from the same family —
  used to silently overwrite the earlier value, which made the surface
  ambiguous (and asymmetric with the existing "extra positional → exit
  2" guard from v1.1.1). v1.1.3 adds per-family `*_seen` guards across
  all four agent-drive verbs and emits `cyim: duplicate flag: --NAME`
  to stderr on the second occurrence.

  Family grouping (a duplicate within any family trips the check):
  - `--expect=<pat>` and `--expect-not=<pat>` — share the same scalar
    slot on `--write` and `--batch`; passing both is a duplicate.
  - `--expect-N=<n>` and `--expect-1` — share the same scalar slot on
    `--replace[-all]`; passing both is a duplicate.
  - `--wc` / `--wc=l` / `--wc=long` — same flag with optional value
    on `--write`/`--replace[-all]`/`--batch`.
  - `--all` — `--batch`-only global mode.

  Error message names the flag actually duplicated (so
  `--expect=foo --expect-not=bar` errors as `--expect-not`, since
  that's the second one parsed). Exit 2 reuses the existing
  "bad CLI args" slot — no new exit code introduced.

### Tests

- `tests/cli_smoke.sh` extended from 28 → 35 cases. New cases (26–32):
  - 26: duplicate `--expect=` on `--write` → exit 2.
  - 27: cross-family `--expect=` + `--expect-not=` on `--write` → exit 2.
  - 28: duplicate `--expect-1` on `--replace` → exit 2.
  - 29: cross-family `--expect-1` + `--expect-N=` on `--replace` → exit 2.
  - 30: duplicate `--wc` on `--write` → exit 2.
  - 31: duplicate `--all` on `--batch` → exit 2.
  - 32: `--grep '^foo'` regression — matches a line containing the
    literal `^foo` byte sequence and does **not** match a line
    containing only `foo` (would invert if `^` were a regex anchor).

### Binary

- `build/cyim` (DCE): **300,640 B** (v1.1.2 was 298,392 B; +2,248 B
  for 8 duplicate-flag guards across the four verbs plus the slightly
  longer `--grep` help string).

## [1.1.2] — 2026-04-26

Patch release — `--batch` agent-drive verb + cyrius toolchain bump to
5.7.7. Closes the cyim pain point in cyrius-bb's tooling field notes
(`tooling-pain-points.md`): "no multi-edit-in-one-call mode … a batch
mode (read a list of <old>=>new> pairs) would be cleaner for larger
refactors."

### Added

- `cyim --batch <file>` — apply N substitutions from stdin, save once.
  Stdin format: NUL-separated alternating tokens
  `OLD1\0NEW1\0OLD2\0NEW2\0…\0`. Token count must be even and ≥ 2;
  the stream must end with a NUL. Each pair applies in order to the
  in-memory buffer; the file is written **once** at the end. **Atomic**
  — failure mid-batch (pair K's OLD missing or non-unique) leaves
  FILE untouched on disk.

  Default per-pair semantics match `--replace`: OLD must be unique in
  the (in-progress) buffer at apply time, exit 5 if not. `--all`
  switches every pair to `--replace-all` (substitute every occurrence).

  Composes with the existing modifier surface:
  - `--wc[=l|=long]` — print `wc(1)` on the post-save buffer.
  - `--expect=<pat>` / `--expect-not=<pat>` — post-save assertion on
    the result; exit 6 on mismatch (file is already saved at that
    point — the assertion is a contract on the *final* result).

  Exit codes:
  - **0** — every pair applied; file saved
  - **1** — save failed
  - **2** — bad CLI args (missing FILE; malformed stdin: empty,
    odd token count, missing trailing NUL, empty OLD)
  - **3** — file not found
  - **4** — pair K's OLD not found in (in-progress) buffer
  - **5** — pair K's OLD occurs more than once and `--all` not passed
  - **6** — `--expect` / `--expect-not` mismatch on final buffer

  Closes the workflow gap noted in `tooling-pain-points.md` — the
  three-chained `--replace` block in cyrius-bb's `cyrius.cyml` rewrite
  is now one call. Stdin format byte-clean: handles em-dashes,
  newlines, the literal `=>` (the sigil the field-notes author
  proposed) — no escape ceremony required because separators are
  NUL bytes, not text.

  Sequel to v1.1.0's `--grep`/`--expect[-not]`/`--expect-N` primitives:
  v1.1.0 closed the *check* boundary jump (no more `cyim … && rg …`),
  v1.1.2 closes the *substitution* boundary jump (no more
  `cyim --replace … && cyim --replace … && …`).

### Changed

- Cyrius toolchain pin: `5.7.1` → `5.7.7` (in `cyrius.cyml [package].cyrius`).

### Tests

- `tests/cli_smoke.sh` extended from 10 → 28 cases. New cases
  (11–25) cover: single pair, sequential multi-pair, non-unique-OLD
  rejection without `--all` (with explicit on-disk atomicity check),
  `--all` global mode, mid-batch failure with on-disk atomicity check,
  empty stdin, odd token count, missing trailing NUL, empty OLD,
  `--expect` / `--expect-not` post-save semantics, interspersed
  modifiers, extra-positional rejection, and a multi-byte-Unicode
  (em-dash) round-trip via `--grep` post-substitution.

## [1.1.1] — 2026-04-26

Patch release — agent-drive CLI flag-parser fix.

### Fixed

- `--write`, `--replace`, `--replace-all`: modifier flags
  (`--wc[=l|=long]`, `--expect=<pat>`, `--expect-not=<pat>`,
  `--expect-N=<n>`, `--expect-1`) are now parseable in any position
  *after the verb*, including interleaved with the positionals or
  after them. v1.1.0 had a front-only modifier loop that bailed at
  the first non-flag arg, so:
  - `cyim --replace OLD NEW --expect-1 FILE` parsed `--expect-1` as
    `FILE` and dropped the real `FILE`, surfacing as exit-3
    `file not found` against the literal path `--expect-1`.
  - `cyim --write FILE --wc=l` silently dropped `--wc=l` (treated as
    a stray after-positional arg, exit 0 with no `wc` output).
  - `cyim --replace OLD NEW --expect-N=1 FILE` had the same shape as
    the `--expect-1` case.

  The fix walks the full argv after the verb, segregating recognized
  modifier flags vs positionals; an unexpected fourth positional
  yields `exit 2` with `unexpected extra argument` on stderr (was
  silently consumed before).

  Note: modifiers BEFORE the verb (`cyim --expect-1 --replace ...`)
  remain out-of-spec — `cyim --help` and the CLAUDE.md surface both
  document modifiers as living between the verb and the positionals.
  An unrecognized first arg falls through to the editor-launch path,
  the same as v1.1.0.

## [1.1.0] — 2026-04-26

Agent-drive CLI surface grows three structural-invariant primitives:
`--grep` (read-only line scan), `--expect` / `--expect-not` (post-write
shape assertion), `--expect-N` / `--expect-1` (pre-substitution count
assertion). Each closes a "tool boundary jump" that previously forced
scripts to chain `rg` / `wc` / `grep -c` around cyim — every check stays
in one binary, one decision, one exit code.

### Added

- `cyim --grep <pattern> <file>` — read-only line scan. Emits
  `FILE:N:LINE` (matches `grep -n` exactly: no spaces around the
  second colon) for every line containing `<pattern>` as a literal
  substring (same matching semantics as `--replace`'s `OLD` — no regex,
  byte-wise compare). Exit codes follow grep(1) convention:
  - **0** — at least one match
  - **1** — no match (file scanned cleanly, just nothing found)
  - **2** — usage error (missing args, empty pattern)
  - **3** — file not found

  Keeps the workflow inside cyim — no `rg` in `PATH`, no shell-escape
  ceremony for special characters in `<pattern>`. Lines without a
  trailing newline still emit (unlike a naive `while read line`).
- `--expect=<pat>` / `--expect-not=<pat>` modifiers on `--write`. After
  the new file content is saved, the resulting buffer is scanned for
  `<pat>`; mismatch returns **exit 6** with a message on stderr
  (`cyim --write: --expect pattern not found in result` or
  `cyim --write: --expect-not pattern present in result`). The file is
  saved either way — the assertion is a contract on the *result*, not
  a save gate. Composes with `--wc` in any order:
  `cyim --write --wc=l --expect="ROUTE_TABLE" handlers.cyr`.

  Closes the structural-invariant case: "after this rewrite,
  `TS_LEX_JSX_SKIP` MUST NOT appear" is now one call (one decision,
  one exit code), not a `cyim --write … && rg -q TS_LEX_JSX_SKIP …`
  chain that loses the connection between edit and check on failure.
- `--expect-N=<n>` / `--expect-1` modifiers on `--replace` and
  `--replace-all`. Asserts `OLD` occurs *exactly* `<n>` times in the
  file *before* substitution; mismatch returns **exit 6** without
  writing. `--expect-1` is sugar for `--expect-N=1`.
  - Takes precedence over the implicit unique/no-match rules — an
    explicit count assertion is the strongest contract the caller can
    express.
  - `--expect-N=0` is the "must be a no-op" idiom: succeeds without
    writing when `OLD` is absent (and honors `--wc` on the unchanged
    file); exits 6 if `OLD` is present.
  - Closes the silent-no-op gap: `--replace OLD NEW FILE` exits 4 when
    `OLD` is missing, but exit 4 is easy to miss in scripts. Pair with
    `--expect-1` and the assertion is explicit.
- `src/cli.cyr` — new helpers backing the surface:
  `_cli_argprefix(arg, prefix)` (modifier-suffix splitter for
  `--expect=…`), `_cli_atoi_nn(s)` (non-negative decimal parser for
  `--expect-N=…`), `_cli_write_buf_range(b, start, end, chunk, cap)`
  (chunked stdout writer for grep line emission — O(N/cap) syscalls
  instead of one per byte), `run_grep(pattern, file_path)` (the line
  walker; handles files without trailing newlines and empty files
  correctly).
- `tests/integration_smoke.py` — 18 new checks covering: `--grep` hit,
  miss, no-args, missing-file, empty-pattern, no-trailing-newline;
  `--write --expect` pass + miss; `--write --expect-not` pass + hit;
  `--wc` + `--expect` compose in either order; `--replace --expect-1`
  match + miss; `--replace-all --expect-N=N` match + mismatch;
  `--replace --expect-N=0` defensive no-op (both branches);
  malformed `--expect-N=<non-int>` exits 2.

### Changed

- Exit code **6** added for assertion failures (`--expect` /
  `--expect-not` / `--expect-N` mismatches). Codes 0–5 unchanged.
  `--grep` overloads exit 1 with grep(1)-conventional "no match"
  semantics — disjoint verb, no collision with the `--write`/`--replace`
  "save failed" meaning of 1.
- `run_write` signature: now `(file_path, wc_mode, expect_pat,
  expect_pol)`. Pass `0, 0` for the trailing pair to preserve pre-1.1
  behavior. `expect_pol`: `0` none, `1` must contain, `2` must not.
- `run_replace` signature: now `(old_str, new_str, file_path, mode,
  wc_mode, expect_n)`. Pass `-1` for `expect_n` to preserve pre-1.1
  behavior (no count assertion).
- Modifier parsing in `src/main.cyr` now uses a per-verb consume loop
  so `--wc`, `--expect`, `--expect-not`, `--expect-N`, `--expect-1`
  can appear in any order between the verb and its positional args.
  Pre-1.1 `--wc` placement (immediately after the verb) still works —
  the new behavior is a strict superset.

## [1.0.2] — 2026-04-26

`--wc` modifier on the agent-drive CLI ops + BUG-001 fix
(silent truncation of `cyim --replace` for `<new>` ≥ ~4 KB).

### Added

- `--wc` modifier may follow `--write`, `--replace`, or `--replace-all`.
  On a successful save, prints `wc(1)` output for the resulting file
  to stdout (matches GNU `wc`'s field order so it drops in for
  existing wrappers):
  - **bare** `--wc`     → `<lines> <words> <bytes> <file>\n`  (matches `wc <file>`)
  - `--wc=l`            → `<lines> <file>\n`                  (matches `wc -l <file>`)
  - `--wc=long`         → alias for `--wc=l`
  Modifier sits between the operation flag and its positional args:
  `cyim --write --wc <file>`,
  `cyim --replace --wc=l <old> <new> <file>`,
  `cyim --replace-all --wc <old> <new> <file>`.
- `src/cli.cyr` — `_cli_count_lines`, `_cli_count_words`,
  `_cli_print_wc` helpers. Word counter follows the POSIX `wc`
  whitespace set (space, tab, LF, VT, FF, CR).
- `tests/integration_smoke.py` — three new checks: `--write --wc`
  full output; `--write --wc=l` lines-only output; `--write --wc=long`
  alias.

### Changed

- `run_write` and `run_replace` now take a trailing `wc_mode`
  parameter (`0` silent, `1` full, `2` lines). Silent (`0`) is the
  pre-1.0.2 behaviour, so existing callers and the `cyim-edit` wrapper
  one-liners need no changes.

### Fixed

- **BUG-001 (P1):** `cyim --replace OLD NEW FILE` no longer falls
  through to a misleading "usage" error (exit 2) when the cmdline
  exceeds 4 KB. Root cause is in `cyrius/lib/args.cyr` —
  `args_init()` reads `/proc/self/cmdline` into a 4096 B stack buffer,
  so any cmdline beyond that gets truncated and `argc` undercounts.
  The upstream stdlib fix lands in cyrius/agnosticos and is re-vendored
  when ready (CLAUDE.md: `lib/` is vendored, never edited from this repo).

  Until then, `src/cli.cyr` ships `_cli_args_reload_big()` — a 2 MB
  heap buffer (Linux ARG_MAX, the kernel's hard cap on argv+envp
  combined) that re-reads `/proc/self/cmdline` and rebinds the
  `args.cyr` globals at startup. Verified at 8 KB and 64 KB NEW args;
  256 KB hits the kernel's per-arg `MAX_ARG_STRLEN` cap before cyim
  runs (out of our control). The workaround is additive (one syscall
  + one `alloc(2 MB)` per invocation) and is retired automatically
  once upstream cyrius lifts the 4096 B cap and we re-vendor.

- `tests/integration_smoke.py` — BUG-001 regression: `--replace`
  with an 8 KB NEW arg and a 64 KB NEW arg both succeed and produce
  the expected substituted file.

## [1.0.1] — 2026-04-25

Agent-drive surface, first-class.

### Added

- `cyim --write <file>` — read stdin, replace `<file>`'s contents
  with it. One syscall path: `buf_load_file` skipped, `buf_clear`
  + `buf_insert` from stdin chunks, `buf_save_file`. No dispatch
  detour. Use case: shell-script "Write the new content here, please."
- `cyim --replace <old> <new> <file>` — substitute the first
  occurrence of `<old>` with `<new>`. **`<old>` must be unique
  in the file.** If it occurs more than once, the command refuses
  with exit 5 (matches the Claude Code Edit invariant — pick a
  more specific OLD or use `--replace-all`).
- `cyim --replace-all <old> <new> <file>` — same, every
  occurrence. Returns exit 0 with the file rewritten regardless
  of count (zero matches still exits 4 — "OLD not found").
- `src/cli.cyr` — new module hosting the three runners +
  `_cli_drain_stdin`, `_cli_match_at`, `_cli_count_matches`,
  `_cli_substitute` helpers. Direct gap-buffer ops; no
  dispatch-chain detour because there's no edit-history /
  mode-state / undo to model — these are tools, not user edits.
- `tests/integration_smoke.py` — three new regression checks:
  `--write` round-trip, `--replace` unique-mode success +
  not-unique exit-5 refusal, `--replace-all` multi-substitution.

### Exit codes (consumer contract)

Mirrors `~/.local/bin/cyim-edit` so existing wrapper scripts can
collapse to `exec cyim --write "$@"` / `exec cyim --replace "$@"`
one-liners:

| Code | Meaning |
|------|---------|
| 0    | Success                                                |
| 1    | Save failed (disk full, permission denied)             |
| 2    | Bad CLI args (missing OLD/NEW/FILE, empty OLD)         |
| 3    | File not found                                         |
| 4    | OLD not found in FILE                                  |
| 5    | OLD occurs more than once and `--replace-all` not used |

### Daimon-orchestrated agent surface

CLAUDE.md's consumer story now points at four CLI shapes:

1. `cyim <file>` — interactive (humans).
2. `cyim --headless <file>` — keystroke stream (low-level agent
   drive, full editor semantics including search/undo/dot/visual).
3. `cyim --write <file>` — high-level "set file content" (matches
   the Claude Code `Write` tool shape).
4. `cyim --replace [--all] OLD NEW <file>` — high-level
   "find/replace" (matches the Claude Code `Edit` tool shape, with
   the same uniqueness invariant by default).

`~/.local/bin/cyim-write` and `cyim-edit` wrapper scripts can now
become `exec` shims; they predated the native surface.

### Receipts at v1.0.1

- DCE binary: 283,984 B (1.0.0 was 275,640 B; +8,344 B for the
  three new runners + helpers).
- 18 / 18 .tcyr suites pass.
- 18 integration checks (15 from 1.0.0 + 3 new for `--write` /
  `--replace` / `--replace-all`).
- 0 CRITICAL / HIGH / MEDIUM security findings (unchanged).

## [1.0.0] — 2026-04-25

First release. The M0–M7 work that started as the M0 scaffold
on 2026-04-25 lands as v1.0.0 the same day — every milestone's
output is in this release because we accumulated everything in
the `[Unreleased]` block and bumped at the close. Future
releases will follow the more typical "ship 0.X.Y patches
between minor bumps" cadence.

### Headline features (v1.0)

- **Modal editor** in the vim lineage: NORMAL / INSERT / COMMAND
  / SEARCH / SEARCH_BACK / VISUAL / VISUAL_LINE.
- **Gap-buffer** with full motion + edit surface.
- **Multi-buffer** registry with `:bn` / `:bp` / `:b N` / `:ls`.
- **Multi-window** splits (`:sp` / `:vsp`) with Ctrl-w h/j/k/l
  navigation and per-leaf status row.
- **Syntax highlighting** via [vyakarana](https://github.com/MacCracken/vyakarana)
  1.0.2 — 11 bundled grammars (c, cyrius, javascript, json,
  markdown, python, rust, shell, toml, typescript, yaml). Per-buffer
  tokenbuf cache keeps render frames at sub-microsecond cost on
  unchanged buffers.
- **Search** (`/` `?` `n` `N` `*` `#`) with case-fold via
  `:set ic`; naive byte-wise scan, no regex (no ReDoS class).
- **Undo / redo** (`u` / Ctrl-r) — snapshot-based, per buffer.
- **Visual mode** + single yank register: `y` / `d` / `p` / `P`.
- **Dot repeat** (`.`) replays the last insert session.
- **`:set` runtime config**: `ic` / `noic` / `number` /
  `nonumber` / `tabstop=N` / `maxfilesize=N`.
- **`.cyimrc`** flat-CYML config with palette overrides + the
  same editor options.
- **Headless / agent-drive** entry point — `editor_run(s, keys, n)`
  drives the same dispatch+apply chain a TTY consumer takes,
  exposed via `cyim --headless [<file>]` for shell scripts and
  agents. Reads keystroke bytes from stdin until EOF or
  `editor_quit`; no `tty_raw`, no alt-screen, no per-frame
  render. Recipe:
  `printf 'iEDIT\x1b:wq\r' | cyim --headless file.cyr`.
- **No embedded scripting language. Ever.** Configuration is
  data, not code. The bulk of vim's historical CVE surface
  (Vimscript injection, modeline RCE, plugin sandbox escapes)
  is structurally absent.

### Receipts at v1.0

- DCE binary: **274,656 B** (~10× smaller than vim, ~38× smaller
  than neovim).
- Source: **~4 200 LOC editor + ~5 100 LOC tests/fuzz/grammars**
  (~125× smaller than vim's editor core).
- **847 .tcyr assertions** across 18 suites.
- **15 integration checks** in `tests/integration_smoke.py` —
  14 PTY-driven (search / undo / dot / visual / multi-window /
  highlight) + 1 headless (subprocess pipe into `cyim
  --headless`).
- **3 fuzz harnesses** (gap-buffer, tokenizer, full-driver), all
  pass `cyrius fuzz`.
- **9 perf benches** in `tests/perf.bcyr` with M5 baseline + M6
  cache-hit win recorded in [`BENCHMARKS.md`](BENCHMARKS.md).
- Security audit: **0 CRITICAL / 0 HIGH / 0 MEDIUM** findings;
  8 LOW findings all triaged with rationale per
  [`docs/audit/2026-04-25-m7-audit.md`](docs/audit/2026-04-25-m7-audit.md).
  External CVE corpus survey at
  [`docs/security/2026-04-25-0day-corpus.md`](docs/security/2026-04-25-0day-corpus.md);
  trust-model ADR at [`docs/adr/0001-trust-model.md`](docs/adr/0001-trust-model.md).
- `cyrius lint` clean of correctness warnings; `cyrius fmt --check`
  clean across all `src/*.cyr`.
- **Dead-code floor at v1.0:** two unreferenced symbols
  retained: `tty_cursor_hide` and `tty_cursor_show`. Both are
  public ANSI helpers in [`src/tty.cyr`](src/tty.cyr); they're
  the natural wiring point for "hide cursor during repaint to
  avoid flicker" — a UX polish that's plausible-near-future.
  Total binary cost of the two: ~80 B. Recorded here so a
  future audit can decide whether to delete or wire.

### Late-bite addition (rolled into 1.0.0)

- `cyim --headless [<file>]` — the agent-drive surface promised
  by M1 ("the keymap dispatch is the API for both human + agent
  drivers") finally exposed at the CLI. The internal
  `editor_run` had been in the binary since M1 bite 6 but
  reachable only from `.tcyr` tests. Discovered missing when an
  external agent tried to shell out to cyim and found the
  TTY-only surface; added before the v1.0 tag so consumers
  shipping against 1.0.x have it from day one.
- Recipe (raw bytes; `printf` for ESC / CR):
  `printf 'iEDIT\x1b:wq\r' | cyim --headless file.cyr`
- `tests/integration_smoke.py` — new headless check via
  `subprocess.run` (no PTY needed); proves the
  load → drive → save → exit path round-trips.
- `docs/guides/usage.md` — "Headless / agent-drive" section
  added under Starting cyim.

### CI / release plumbing (v1.0 ship-prep)

- `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md` —
  ship-prep root files. SECURITY.md cross-references the M5/M7
  audit docs, the trust-model ADR, and explains what's in/out
  of scope for security reports.
- `.github/workflows/ci.yml` rewritten — modeled on owl's
  proven shape. Now has: `workflow_call` trigger (release.yml
  reuses it as a gate), ELF verify, `cyrius lint` per-file
  with non-cosmetic-warning hard fail, `cyrius test`,
  `cyrius fuzz`, `cyrius bench tests/perf.bcyr` (compile-only
  smoke), `python3 tests/integration_smoke.py` (PTY E2E), DCE
  parity check (re-runs PTY smoke against the `CYRIUS_DCE=1`
  binary), plus a separate `security` job (regression guards
  for /bin/sh, sys_system, F-1 control-byte sub, F-2 file-size
  cap, F-3 cmdbuf cap, oversized stack buffers per CLAUDE.md
  rule) and a `docs` job (required-files coverage + version
  consistency: VERSION = CHANGELOG section = cyrius.cyml
  `${file:VERSION}` indirection = `print_version` string in
  src/main.cyr).
- `.github/workflows/release.yml` rewritten — semver-tag
  trigger, full CI gate via `workflow_call`, version-verify
  job, build matrix (x86_64-linux today; matrix expands as the
  Cyrius toolchain gains targets), source tarball, SHA256SUMS,
  `softprops/action-gh-release@v2` with the release body pulled
  from the matching CHANGELOG section (auto-prerelease on
  `0.x` tags). Packaged artifact ships binary + grammars +
  README + LICENSE + CHANGELOG + VERSION + SECURITY.md; no
  vendored lib/ (consumers run `cyrius deps` themselves).

### Milestones rolled into v1.0

- **M0** (2026-04-25) — scaffold (boots / prints / exits).
- **M1** — gap-buffer + raw-mode TTY + modal dispatch (8 bites).
- **M2** — syntax highlighting via vyakarana (6 bites).
- **M3** — multi-buffer + splits + window navigation (6 bites).
- **M4** — search, undo, visual, `.` repeat, `:set` + `.cyimrc`
  (6 bites).
- **M5** — polish: docs, perf benches, fuzz, receipts (4 bites).
- **M6** — P(-1) hardening: tokenbuf cache, F-1/F-3/F-4 closures,
  cleanliness gate, refactor pass (6 bites).
- **M7** — Security audit: 0day CVE corpus survey, checklist
  re-walk, F-2 fix, trust-model ADR, M7.5 CVE verification pass
  (5 bites).

For per-milestone detail, see the M2-M7 sections below (preserved
from the [Unreleased] block at the time of release).

---

### Added (M2)
- `[deps.vyakarana]` block in `cyrius.cyml` — pinned to vyakarana
  1.0.2 via git tag; pulls `dist/vyakarana.cyr` into `lib/`.
- `grammars/` directory bundled from vyakarana (11 languages: c,
  cyrius, javascript, json, markdown, python, rust, shell, toml,
  typescript, yaml). Resolved at runtime via `/proc/self/exe` so
  the binary works regardless of cwd.
- `src/highlight.cyr` — vyakarana wrapper: `highlight_init`
  resolves grammars/ via /proc/self/exe and pre-loads bundled
  grammars (suppressing vyakarana's lazy cwd-relative bootstrap
  via `_grammars_bootstrapped = 1`). `highlight_buf(b, lang)`
  copies the gap-buffer to a NUL-terminated heap cstr and calls
  vyakarana's `tokenize_source`. `highlight_kind_at(tb, pos)`
  linear-scans for the token covering `pos`, returning a TK_*
  constant; falls back to `TK_WHITESPACE` on uncovered positions
  or a null tokenbuf.
- `tests/highlight.tcyr` — 31 assertions: unknown-lang returns 0,
  Cyrius `var x = 42` token-kind layout (KEYWORD/IDENT/OPERATOR/
  NUMBER/WHITESPACE), `fn main() { return 0; } # done` covering
  PUNCTUATION + COMMENT-to-EOL, double-quoted STRING literal,
  empty buffer is safe, null tokenbuf is safe.
- `src/lang.cyr` — extension-based language detection.
  `detect_language_from_path(path)` returns one of vyakarana's
  bundled grammar names (cyrius/shell/python/javascript/typescript/
  rust/c/toml/json/yaml) or `"plain"`. Case-insensitive on the
  extension; suffix match (not contains) so `.rsync` doesn't match
  `.rs`. NULL path safely returns `"plain"`.
- `tests/lang.tcyr` — 37 assertions over 8 groups: index lookup,
  cyim's own .cyr/.tcyr/.bcyr/.fcyr/.cyml mappings, every
  language's primary extension, case-insensitivity, full directory
  paths, no-extension misses, NULL path, suffix-vs-contains
  edge cases.
- `src/render.cyr` extended with the M2 highlighting layer:
  `theme_token_color(kind)` (ten-kind palette → 256-color ANSI
  index, -1 for "no color"); `render_build_line(b, line, cols, tb,
  out, max)` materializes one rendered line into a caller buffer,
  emitting fg-escape transitions and resets at kind boundaries with
  an unconditional reset before the trailing CRLF when a color is
  still active. `render_line` and `render_frame` gained a `tb`
  parameter — `tb == 0` is the plain fallback.
- `tests/render.tcyr` — 27 assertions: palette spot-checks, plain
  rendering (incl. empty buffer, empty interior line, `cols`
  truncation), highlighted `var x` byte-for-byte ANSI verification,
  trailing-comment final-reset path, empty interior line stays
  uncolored even with a tokenbuf.
- `src/main.cyr` wired through M2: detects language from
  `file_path` via `detect_language_from_path`, calls
  `highlight_init` once at startup, retokenizes the buffer per
  frame and threads the tokenbuf into `render_frame`. Per-frame
  retokenize is the M2 cost note (incremental retokenize lands at
  M5 perf if a real workload complains).
- `tests/integration_smoke.py` extended with one new check:
  opens `/tmp/cyim-smoke-fixture.cyr`, sends `:q!`, captures PTY
  output, asserts both `ESC[38;5;141m` (keyword fg) and `ESC[0m`
  (reset) appear in the render stream — proving end-to-end that
  syntax highlighting is firing through the live render path.
- `src/cyimrc.cyr` — flat-CYML config parser for palette
  overrides. `cyimrc_load_path(path)` reads the file and applies
  any `palette.<kind> = <code>` lines to a 10-slot table indexed
  by TK_*. `cyimrc_load()` loads `./.cyimrc` (XDG search comes at
  M4 when the config surface widens to keymaps + tab width + line
  numbers). `cyimrc_palette(kind)` returns the override value or
  -1; `theme_token_color` consults it before falling through to
  the bundled palette. Comments (`#`), blank lines, and arbitrary
  whitespace around `=` are tolerated; malformed values silently
  preserve the previous slot value.
- `tests/cyimrc.tcyr` — 22 assertions over 6 groups: missing-file
  is a no-op, basic palette overrides apply, `theme_token_color`
  honors them, comments/blank-lines/whitespace tolerance, malformed
  lines don't poison earlier good values, ident + punctuation
  overrides work too.

### Added (M3)
- `src/buflist.cyr` — buffer registry. `Buffer` record (24 B:
  `buf` / `file_path` / `modified`); editor state grew 64 → 80
  bytes for `buffer_list` (vec) + `active_buf_idx`. `bl_init`
  seeds the registry from the editor's current buf (idempotent;
  safe to call multiple times). `bl_add(buf, path)` appends
  without switching. `bl_set_active(i)` snapshots the editor's
  per-buffer fields into the previous slot, then loads the new
  slot — `editor_buf` / `editor_modified` / `editor_file_path`
  remain the fast-path read mirror so existing code is unaffected.
  `bl_next` / `bl_prev` wrap; no-op on a one-buffer registry.
- `src/command.cyr` — three new commands: `:bn` / `:bp` / `:b N`.
  `:b N` returns ERR_UNKNOWN_CMD on out-of-range or non-numeric
  argument.
- `tests/buflist.tcyr` — 52 assertions over 14 groups: lazy-init
  + idempotence, append-without-switch, snapshot/load round-trip
  preserves modified + file_path per buffer, out-of-range bad
  inputs leave state untouched, no-op switches, wrap-around for
  next/prev, single-buffer next/prev are safe no-ops, full
  end-to-end via `command_execute` for `:bn` / `:bp` / `:b N`,
  and `:ls` formatting (active marker, modified flag from live
  editor state, status cleared by next keystroke).
- `src/mode.cyr` — editor state grew 80 → 88 bytes for
  `status_message` (cstr or 0). `editor_status` /
  `editor_set_status` accessors. `editor_step` clears it at the
  top of every step so commands set it for exactly one render
  frame.
- `src/render.cyr` — `render_status` displays the message in
  place of the mode tag when present (truncated to `cols`).
- `src/command.cyr` — `:ls` writes the buffer registry into a
  static 4 KB scratch (`_cmd_ls_buf`) and pins it as the status
  message: `N[*]: path-or-[scratch] [+]?` per entry, ` | `
  separator, active marked with `*`, modified flag pulled from
  live editor state for the active slot.
- `src/window.cyr` — window tree skeleton. `Window` record
  (72 B): `type` (LEAF / SPLIT_H / SPLIT_V), `buf_idx`,
  `child_a` / `child_b`, `ratio` (out of `WIN_RATIO_FULL` =
  1000), and a four-i64 inline rect populated by `window_layout`.
  `window_new_leaf` / `window_new_split` allocate, accessors
  read each field, `window_layout` recursively assigns rects
  with a 1-cell minimum clamp on degenerate ratios,
  `window_count_leaves` / `window_collect_leaves` traverse
  depth-first, `window_leaf_at(row, col)` does point-in-rect
  lookup.
- `tests/window.tcyr` — 85 assertions over 14 groups: leaf
  construction, single-leaf full rect, h-split divides height,
  v-split divides width, nested splits compose, degenerate
  ratios clamp to 1 cell on both axes, leaf counting,
  depth-first leaf collection order, point-in-rect lookup,
  `window_init` lazy + idempotent, `window_split_active` for
  H and V (with parent links wired and a 3-leaf composite
  rect-fits assertion against an 80×24 frame), and
  `window_replace_child` rewire semantics.
- `src/window.cyr` extended with `parent` ptr (72 → 80 B per
  Window) + `window_replace_child(parent, old, new)` rewire
  helper. New editor-state integration:
  `editor_window_root` / `editor_active_leaf` accessors,
  `window_init(s)` (lazy + idempotent: builds a single LEAF
  root from `bl_active_index`), `window_split_active(s, type)`
  (replaces active leaf with a SPLIT containing two leaves of
  the same buf_idx; focus stays on the original leaf, now
  child_a).
- `src/mode.cyr` — editor state grew 88 → 104 bytes for the
  window-tree pair (`window_root` @ 88, `active_leaf` @ 96).
- `src/command.cyr` — new commands `:sp` and `:vsp` thin
  wrappers around `window_split_active`.
- `src/main.cyr` — `run_editor` now calls `window_init(s)`
  after `bl_init`, so the binary always lands on the
  multi-window render path.
- `src/render.cyr` — `render_build_line_naked` (CRLF-less
  line builder so each leaf places its lines via `tty_move`),
  `_render_leaf` (per-leaf retokenize + write, vim's `~` past
  EOF), `_render_frame_multi` (layout → walk leaves → status
  → cursor in active leaf). `render_frame` dispatches by
  `editor_window_root != 0`; legacy single-buffer path stays
  for the test suite.
- `src/mode.cyr` — multi-byte prefix state (`prefix_pending`
  at offset 104; editor state grew 104 → 112 B). New constants
  `KEY_CTRL_W = 23` and `ACT_WIN_LEFT/DOWN/UP/RIGHT` (400-403).
  `editor_dispatch` consumes Ctrl-w in NORMAL by setting the
  prefix and returning ACT_NONE; the next byte is interpreted
  with the prefix (mapped to ACT_WIN_* on h/j/k/l, otherwise
  swallowed as ACT_NONE).
- `src/window.cyr` — `window_navigate(s, dx, dy)` re-runs
  layout against an 80×23 default frame (cheap, idempotent),
  probes the cell adjacent to the active leaf's edge, and
  switches focus + buffer mirror via `bl_set_active` +
  `editor_set_active_leaf` if a different leaf covers that
  point. `window_apply` routes the four ACT_WIN_* ids;
  non-window actions return 0.
- `src/driver.cyr` — `editor_step` chain extended with
  `window_apply` after `command_apply`.
- `tests/window.tcyr` — 130 assertions total (20 new for
  close-active): last-leaf close sets `editor_quit`,
  split close moves focus to surviving sibling, nested split
  close replaces parent with sibling subtree, `:q` on dirty
  still refused, `:q` on clean leaf in a split closes that
  leaf without exiting, second `:q` exits when only one leaf
  remains.
- `src/window.cyr` — `window_close_active(s)`: collapses the
  active leaf out of its parent split (sibling becomes the
  surviving subtree); when the leaf IS the root,
  `editor_quit` is set so the main loop exits. Buffer
  registry is untouched — closed buffers stay accessible via
  `:ls` / `:b N`.
- `src/command.cyr` — `:q` / `:q!` / `:wq` route through
  `window_close_active` instead of setting `editor_quit`
  directly. Behaviour: `:q` closes the active leaf (dirty
  refusal preserved); `:q!` always closes; `:wq` saves then
  closes. `:e <path>` rewritten as registry-aware: previously
  refused on dirty current buffer; now adds the new file as
  a fresh registry slot, switches active to it, and preserves
  the previous buffer's modified state in its slot.
  `:e <already-open-path>` switches to the existing slot
  without re-reading.
- `src/render.cyr` — per-leaf status row at the bottom of
  every leaf rect (≥2 rows). Format: `[*N: path-or-[scratch] [+]?]`
  padded to rect_w; reverse-video (ESC[7m...ESC[0m) for the
  active leaf so the user can see at a glance which window
  has focus. Cursor positioning updated to clip at the
  content row (one above status), not the leaf's bottom edge.
- `tests/integration_smoke.py` — extended with the M3
  multi-window check: opens file A, vsplits, `:e B`,
  Ctrl-w l, `:sp`, `:e C`, then `:q :q :q :q` to cascade-close
  all four leaves. Asserts every filename appears in the
  rendered PTY stream and that the active-leaf reverse-video
  escape (`ESC[7m`) fires.

### Added (M4)
- `src/mode.cyr` — modes `MODE_SEARCH = 3` and
  `MODE_SEARCH_BACK = 4`. Action ids 25-30:
  `ACT_TO_SEARCH` / `ACT_TO_SEARCH_BACK` (mode-changing
  on `/` / `?`), `ACT_SEARCH_EXECUTE` / `_CANCEL` (Enter /
  Esc inside SEARCH), `ACT_SEARCH_REPEAT` / `_REPEAT_BACK`
  (`n` / `N` in NORMAL). Editor state grew 112 → 128 bytes
  for `search_pattern` (cstr) + `search_direction`
  (0=forward, 1=back) so `n`/`N` survive mode transitions.
  Dispatch reuses cmdbuf for SEARCH-mode pattern entry —
  same APPEND/BACKSPACE actions, just different
  EXECUTE/CANCEL ids that route to search instead of `:`.
- `src/search.cyr` — naive byte-wise substring scan with
  one wrap-around. `search_forward` starts at cursor + 1
  (so a repeat doesn't lock onto the current match);
  `search_backward` starts at cursor - 1 with backward
  scan + end-wrap. `search_apply` snapshots the cmdbuf
  pattern as a heap cstr on EXECUTE, dispatches to the
  right scan, sets `ERR_UNKNOWN_CMD` when no match.
- `src/render.cyr` — status row now prefixes `/` for
  MODE_SEARCH and `?` for MODE_SEARCH_BACK; cursor is
  positioned in the cmdline area for both.
- `src/driver.cyr` — `editor_step` chain extended with
  `search_apply` (after `window_apply`).
- `tests/search.tcyr` — grew to 59 assertions: 37 from the
  initial bite (forward/backward scan + `n`/`N` cycle +
  cancel + cmdbuf edits + no-match + `+1` offset + empty
  pattern), 18 added for `*` (next word under cursor) /
  `#` (previous word) including whitespace + single-
  occurrence + word-extraction edge cases, plus 4 new for
  `:set ic`-driven case-fold scans (alpha FOO ↔ foo).
- `src/search.cyr` — `_search_word_under_cursor(s)` walks
  the cursor's CCLASS_WORD run forward + backward and
  returns a NUL-terminated heap copy. `*` saves it as the
  search pattern, sets direction forward, runs the scan;
  `#` does the same in reverse. Whitespace / EOF cursor
  is a no-op. The scan helpers gained a `fold` parameter
  consulted by `search_forward` / `_backward` from
  `editor_cfg_ignorecase`; `:set ic` flips it.
- `src/undo.cyr` — snapshot-based undo / redo per buffer.
  Snapshot record (24 B): `data` heap copy + `len` +
  `cursor`. `Buffer` record grew 24 → 40 B for `undo_stack`
  and `redo_stack` vec slots. `undo_record_pre_op` is the
  single hook driver fires before any mutating action;
  `undo_pop` snapshots-then-restores via the redo stack;
  redo is symmetric. New edit clears the redo stack. M4's
  cost note: O(buf_len) per edit; M5 perf can compress.
- `tests/undo.tcyr` — 24 assertions: empty undo is no-op,
  `iabc<Esc>u` empties + Ctrl-r restores, multi-step
  unwinds insert sessions one at a time, new edit clears
  redo, `x` records its own snapshot, undo on a
  no-edits-yet buffer is no-op, undo stacks are per-buffer.
- `src/visual.cyr` — VISUAL / VISUAL_LINE selection with
  anchor stamping on entry, `y` (capture to register), `d`
  (capture + delete + mark modified), `p` / `P` paste
  from register. Single-register model (no a-z named
  registers; system clipboard deferred to post-v1.0 per
  roadmap). `_visual_delete` recorded under undo so visual
  delete is rollback-safe. Editor state grew 128 → 152 B
  for `visual_anchor` + `yank_register` + `len`.
- `tests/visual.tcyr` — 36 assertions: v / V enter
  modes + stamp anchor; selection lo / hi computed
  correctly char-wise and line-wise (snap to line); y /
  d capture-only / capture-+-delete; p / P paste at
  before / after cursor; empty register is safe; y → p
  duplicates the selection; d is undo-able; v / V
  toggling and swapping; VISUAL swallows insert/command
  transition keys.
- `src/driver.cyr` — `editor_step` chain extended with
  `visual_apply` (after `undo_apply`) and pre-mutation
  undo snapshot now covers `ACT_VISUAL_DELETE`,
  `ACT_PASTE_AFTER`, `ACT_PASTE_BEFORE`. New
  dot-repeat tracking — `_dot_begin` / `_dot_record_byte`
  / `_dot_replay` — captures byte-by-byte during INSERT
  sessions; `.` (ACT_DOT_REPEAT) snapshot-replays through
  recursive `editor_step` calls.
- `tests/dot.tcyr` — 19 assertions: dot_buf records bytes
  typed in `iabc<Esc>`; `.` replays at current cursor;
  multiple `.` accumulate; `a` (entry_key=97) recorded
  separately from `i`; `.` with no prior edit is a no-op;
  new insert overrides dot_buf; empty session (`i<Esc>`)
  replays nothing; dot state survives buffer switches.
- `src/cyimrc.cyr` — config-key parsing: `ignorecase`,
  `line_numbers`, `tabstop`. Parsed values held in
  module globals (`-1` sentinel = "not set"); `main.cyr`
  applies them to editor state right after `cyimrc_load()`
  unless the file left a sentinel.
- `src/command.cyr` — `:set <option>`: `ic` / `noic` for
  ignorecase, `number` / `nonumber` for line_numbers,
  `tabstop=N` for tab width. Unknown option →
  `ERR_UNKNOWN_CMD`. `tests/command.tcyr` extended with
  12 new assertions covering each toggle plus the
  unknown-option path.
- `src/mode.cyr` — editor state grew 152 → 200 bytes:
  `dot_entry_key` / `dot_buf` / `dot_recording` (M4.5)
  and `cfg_ignorecase` / `cfg_line_numbers` /
  `cfg_tabstop` (M4.6). New action ids: 14-15
  (TO_VISUAL / TO_VISUAL_LINE), 25-32 (search infra),
  210-211 (UNDO / REDO), 220-221 (PASTE_AFTER / BEFORE),
  230-231 (VISUAL_YANK / DELETE), 240 (DOT_REPEAT). Two
  new modes (VISUAL = 5, VISUAL_LINE = 6) with their
  own dispatch arms swallowing insert/command keys so
  the selection isn't lost mid-stream.
- `tests/integration_smoke.py` extended with three M4
  scenarios: `/foo<Enter>iX<Esc>u:wq` proves search +
  undo + save round-trip is identity; `iAB<Esc>$aCD<Esc>0.:wq`
  proves `.` replays the last insert at the new cursor;
  `vlldp:wq` proves visual-delete + paste round-trip.

### Added (M5)
- `docs/guides/usage.md` — getting started for the day-1 vim user.
  Modes table, NORMAL bindings cheat-sheet, INSERT semantics, search
  behaviour, visual + register, multi-file + windows, save/quit,
  differences-from-vim section, troubleshooting.
- `docs/guides/keymap.md` — full keybinding reference. Per-mode
  tables (NORMAL motions, edits, mode transitions, search repeat,
  Ctrl-w window navigation; INSERT; COMMAND; SEARCH; VISUAL).
  Action-id column links every binding to the dispatcher's enum. Also
  documents the action-ID space layout (10s = transitions, 100s =
  motions, 200s = edits, 220s = paste, 230s = visual, 400s = window).
- `docs/guides/cyimrc.md` — config schema. File location, format
  rules, palette overrides table (10 token kinds + bundled defaults),
  editor options table (`ignorecase`, `line_numbers`, `tabstop`),
  boot order, forward-compat policy, and an explicit
  "what's not in the config surface" section for vim users hunting
  for `:nmap` / `:autocmd` / `:!cmd`.
- `docs/audit/2026-04-25-security-audit.md` — initial security audit.
  Internal-only pass against CLAUDE.md's security-hardening checklist;
  external CVE corpus survey deferred to M7. Six findings filed:
  - **F-1 [MEDIUM]** Terminal escape injection — buffer content with
    raw ESC bytes echoes to terminal verbatim. Fix: control-byte
    substitution in render. Tracked for M5 polish or M6.
  - **F-2 [LOW]** Unbounded `:e` file load (DoS).
  - **F-3 [LOW]** Unbounded cmdbuf grow (DoS).
  - **F-4 [LOW]** `_dot_replay` silently fails on > 2048-byte
    insert.
  - **F-5 [LOW]** `:e <path>` accepts arbitrary paths (assumed
    trust model — documenting for future restricted-mode).
  - **F-6 [LOW]** `grammar_load` reads from search path
    (supply-chain shape note for future user-grammar overlays).

  No CRITICAL or HIGH findings — the obvious vim/neovim vuln classes
  are absent by design (no embedded scripting, no `:!cmd`, no
  plugins, no modeline parsing).

- `tests/perf.bcyr` — 8 microbenchmarks driven by `cyrius bench`.
  Gap-buffer fill (1 / 10 / 100 MB), cursor moves on 10 MB, search
  scan (best / worst / case-fold worst), `render_build_line` ×
  1000, `highlight_buf` 1 MB. Surfaces the M2-deferred
  tokenization hot-path: 269 ms / MB → ~3.7 fps for per-frame
  retokenize on a 1 MB file. Flagged for M6 hardening (cache
  tokenbuf keyed by version-counter).
- `BENCHMARKS.md` — top-level perf log. M5 baseline tables
  (gap-buffer, cursor moves, search, render, highlight),
  vim/nvim comparison receipts, test-surface receipts, build
  size by milestone.
- `fuzz/buffer.fcyr` — 10 K random gap-buffer ops with cursor /
  buf_len invariants. Deterministic LCG seed.
- `fuzz/tokenizer.fcyr` — 100 random 1 KB buffers through
  `highlight_buf`; walks every emitted token's kind / start /
  len; asserts spans stay inside `buf_len` and kind is in
  TK_IDENT..TK_ERROR.
- `fuzz/driver.fcyr` — 5 K random keystrokes through
  `editor_step` with a 70/30 printable/control bias; mode +
  cursor + `buf_len` invariants.
- `cyrius.cyml` — `bench` added to stdlib deps for the
  `lib/bench.cyr` framework.

### Added (M6)
- `src/buffer.cyr` — gap-buffer header grew 32 → 64 B for the
  tokenbuf cache: `version` (bumped on every content mutation),
  `cached_tb`, `cached_version`, `cached_lang`. Accessors:
  `buf_version` / `buf_bump_version` / `buf_cached_*` /
  `buf_set_cache`. Mutation helpers (`buf_insert_byte`,
  `buf_delete_left`, `buf_delete_right`, `buf_clear`) now bump
  the version. Cursor moves don't.
- `src/highlight.cyr` — `highlight_buf` consults the per-buffer
  cache: hits when (cached_tb != 0, cached_version == version,
  cached_lang ptr == lang). Pointer-equality is robust because
  `lang_name(i)` returns stable string literals. Closes the
  M5-flagged 3.7 MB/s tokenize hot path — read-only render
  frames now hit a 17 ns pointer compare.
- `src/render.cyr` — `render_ctrl_substitute(c)` returns the
  `^X`-encoded second byte for control bytes (< 0x20 except Tab,
  plus 0x7F DEL). Tab is preserved (indent display); LF never
  reaches the path (line iterator stops at line_end). Both
  `render_build_line_naked` and `render_build_line` now substitute
  control bytes before emitting them — closes M5 audit F-1
  (terminal escape injection). Substituted bytes count as 2 visible
  columns.
- `src/command.cyr` — `command_append` caps cmdbuf at
  `COMMAND_MAX_LEN = 4096`; overflow drops the byte and surfaces
  a status message. Closes audit F-3.
- `src/driver.cyr` — `_dot_replay` snapshot cap raised 2048 →
  16384; overflow surfaces a status message instead of silent
  no-op. Closes audit F-4.
- `tests/perf.bcyr` — new bench `highlight_buf_cache_hit_x1000`
  measures the cache-hit path. M6 result: 17 μs total / 1000 calls
  = ~17 ns per call. ~15.5 million× faster than the cold-tokenize
  baseline (265 ms).
- `tests/render.tcyr` — 23 new assertions covering F-1: ESC /
  BEL / DEL all substituted as `^X`; Tab preserved verbatim; the
  `render_ctrl_substitute` unit table.
- `tests/command.tcyr` — 3 new assertions covering F-3: cmdbuf
  caps at `COMMAND_MAX_LEN`, byte past cap dropped, overflow
  status message set.
- `BENCHMARKS.md` — M6 perf delta table at the top: cache-hit
  ~15.5M× win on the read-only render path; +27% raw-fill cost
  from the per-byte version bump (acceptable trade-off given
  the editing workflow has more renders than mutations).
- `src/mode.cyr` — refactor: the byte-identical SEARCH and
  SEARCH_BACK dispatch arms collapsed into one `||`-guarded
  block (zero behavior change).
- `src/render.cyr` — refactor: the three nearly-identical
  cmdline-prefix render arms (COMMAND / SEARCH / SEARCH_BACK)
  collapsed via a new `_render_cmdline(s, prefix_byte, cols)`
  helper; the three cursor-positioning arms in
  `_render_frame_multi` collapsed into a single `||` branch.
  Net: ~50 lines of duplication removed, zero behavior change.
- `cyrius/docs/development/proposals/relax-uninitialized-var-or-improve-error.md`
  — proposal filed upstream against cc5 5.7.x: relax the
  parse-time rejection of `var X;` (uninitialized) or improve the
  diagnostic to point at the missing initializer rather than the
  `;`. Discovered while writing `fuzz/driver.fcyr` — the misleading
  error message cost ~10 minutes of debugging time across two
  hits in M5.

### Added (M7)
- `docs/security/2026-04-25-0day-corpus.md` — external CVE
  corpus survey, organized into 13 attack classes (modeline RCE,
  regex backtracking, terminal escape injection, integer
  overflow, scripting sandbox escapes, plugin supply chain,
  large-input DoS, TOCTOU, format strings, paste-as-command,
  path traversal, memory corruption, Unicode parsing). Each
  class maps to cyim's posture — *refused-by-design*, *closed*,
  *open*, or *documented*. Includes a top-of-doc note: specific
  CVE references are pending external verification (M7.5
  WebFetch pass against NVD / MITRE / vim CHANGELOG); class
  taxonomy and cyim-posture mapping are independent and stand
  on their own.
- `docs/audit/2026-04-25-m7-audit.md` — second-pass audit re-walks
  CLAUDE.md's security-hardening checklist with the corpus's 13
  classes in hand. Triages M5 carryover findings and files five
  new findings (M7-1 through M7-5). All M5 audit findings now
  closed or documented; **0 CRITICAL / 0 HIGH / 0 MEDIUM**
  remaining.
- `docs/adr/0001-trust-model.md` — Architecture Decision Record
  documenting cyim's threat model: interactive editor for a
  single local user; not a privilege boundary. Fixes the
  long-running ambiguity around F-5 / M7-3 / M7-4. Future
  setuid mode, restricted mode, or daimon-driven sandbox would
  need follow-up ADRs to widen / narrow the trust model.
- `src/mode.cyr` — editor state grew 200 → 208 bytes for
  `cfg_max_filesize` (default 100 MB). New error
  `ERR_FILE_TOO_LARGE` (6) for `:e` size-cap rejections.
- `src/command.cyr` — `_cmd_file_size(path)` opens-lseeks-closes
  to get a file's byte size before allocating any buffer.
  `_cmd_e` now pre-checks against `editor_cfg_max_filesize(s)`
  and refuses with `ERR_FILE_TOO_LARGE` if the file exceeds the
  cap. Closes M5 audit F-2 (corpus Class 7).
- `src/command.cyr` — `:set maxfilesize=N` runtime toggle. The
  `_cmd_match_kv(cb, start, len, prefix)` helper consolidates
  the prefix-match logic for both `:set tabstop=N` and
  `:set maxfilesize=N` (refactor: ~20 lines of nested-if
  duplication removed).
- `tests/command.tcyr` — 9 new assertions covering F-2: `:e`
  refuses files larger than the cap with `ERR_FILE_TOO_LARGE`,
  raising the cap allows the same file, `:set maxfilesize=N`
  updates the cap at runtime.
- `docs/guides/usage.md` — troubleshooting note added for the
  M7-5 byte-vs-glyph column-counting distinction (cursor
  positions are byte offsets, not glyph offsets — matches vim's
  `:set encoding=latin1`).

### Status (M7)
- All 4 M7 bites landed (corpus survey, checklist re-walk,
  remaining-findings closure, closeout) plus M7.5 (WebFetch CVE
  verification) queued as a follow-up.
- 847 .tcyr assertions across 18 suites + 14 PTY end-to-end
  checks + 3 fuzz harnesses + 9 perf benches; all green.
- DCE binary: 274,656 B (M6 was 273,912 B; +744 B for F-2 fix).
- **Security audit triage at end of M7:**
  - **0 CRITICAL / 0 HIGH / 0 MEDIUM** findings.
  - 8 LOW findings, all triaged: F-2 fixed in M7; F-3 / F-4 /
    M5 F-1 closed in M6; F-5 / M7-3 / M7-4 documented per ADR
    0001 (interactive-local-user trust model); M7-1 deferred
    (tabstop overflow surfaces only when the consumer exists);
    M7-2 deferred (user-grammar overlay supply chain — feature
    not yet shipped); M7-5 documented in usage.md (byte-vs-glyph
    column counting).
- **v1.0 gate clear:** CLAUDE.md's "CRITICAL/HIGH must close
  before v1.0" rule satisfied.
- M7.5 — CVE verification pass (WebSearch + WebFetch against
  NIST NVD, MITRE, vim/neovim GitHub Security Advisories,
  Red Hat / Ubuntu / SUSE bulletins). The corpus survey now
  carries verified CVE citations with primary-source links per
  class: CVE-2019-12735 / CVE-2016-1248 / CVE-2002-1377
  (modeline RCE), CVE-2017-17087 / CVE-2017-1000382
  (swap files), CVE-2008-2712 (Vimscript injection),
  CVE-2023-4738 (heap overflow in vim_regsub_both),
  CVE-2022-0413 / CVE-2022-0351 / CVE-2021-3778 / CVE-2025-22134
  (memory corruption family), GHSA-q22m-h7m2-9mgm /
  GHSA-6g74-hr6q-pr8g / GHSA-f2m2-v387-gv87 (vim integer
  overflow advisories), GHSA-2gmj-rpqf-pxvh / CVE-2026-34714
  (tabpanel %{expr} format-string-class), CVE-2017-8386 (less
  paste-as-command bypass via git-shell), CVE-2013-1862
  (Apache mod_rewrite — exemplary terminal-escape-injection),
  GHSA-6f9m-hj8h-xjgj (neovim treesitter path traversal). The
  corpus's "verification pending" warning was removed; the
  audit-doc cross-reference updated to match.

### Status (M6)
- All 6 M6 bites landed: tokenbuf cache, F-1 escape-injection
  fix, F-3/F-4 caps, cleanliness gate, refactor pass, closeout.
- 838 .tcyr assertions across 18 suites + 14 PTY end-to-end
  checks + 3 fuzz harnesses + 9 perf benches; all green.
- DCE binary: 273,912 B (M5 was 262,504 B; +11 KB for the
  cache slots + control-byte substitution + cap-and-message
  handling).
- M5 audit findings closed: F-1 fixed (control-byte
  substitution); F-3 fixed (cmdbuf cap + status); F-4 fixed
  (replay cap raised + status). F-2 (file-load DoS) and F-5/F-6
  (path traversal / supply-chain notes) remain documented for
  M7 / post-v1.0 work.
- M6 perf wins: tokenbuf cache → 15.5M× on read-only render
  path. Trade-off: +27% raw-fill cost from version bump.
- `cyrius lint`: 0 correctness warnings; ~30 advisory line-length
  warnings (style only).
- `cyrius fmt --check`: clean across all `src/*.cyr`.

### Status (M5)
- All 4 M5 bites landed: docs pass (usage / keymap / cyimrc /
  initial security audit), perf benchmarks (1/10/100 MB
  fixtures), fuzz harnesses, receipts.
- 812 .tcyr assertions across 18 suites + 14 PTY end-to-end
  checks + 3 fuzz harnesses + 8 performance benchmarks; all
  green.
- DCE binary: 262,504 B (M4 was 256,344 B; +6 KB for `:set`
  cfg fields + `lib/bench.cyr` dep).
- M5 baseline benches recorded in `BENCHMARKS.md`. Hot path
  identified: vyakarana tokenization at ~3.7 MB/s. Flagged for
  M6 hardening with proposed fix (tokenbuf cache by version).
- Initial security audit (`docs/audit/2026-04-25-security-audit.md`)
  filed with 0 CRITICAL / 0 HIGH / 1 MEDIUM (F-1: terminal
  escape injection from buffer content) / 5 LOW. Full M7 audit
  will pair with external CVE corpus survey.

### Status (M4)
- All 6 M4 bites landed: `/?nN` search + n/N repeat,
  `*`/`#` word search, undo/redo, visual + yank/paste,
  `.` dot-repeat, `:set` + `.cyimrc` config.
- 812 .tcyr assertions across 18 suites + 14 PTY
  end-to-end checks (5 M1 + 2 M2 + 4 M3 + 3 M4).
- DCE binary: 256,344 B (M3 was 226,064 B; +30,280 B for
  search + undo stacks + visual + dot recording + config).
- M4 success criterion verified: vim muscle memory survives
  a full editing session — `/`, `?`, `n`, `N`, `*`, `#`,
  `u`, Ctrl-r, `v`, `V`, `y`, `d`, `p`, `P`, `.`, `:set`
  all behave as expected; integration smoke proves
  search + undo + dot + visual all work end-to-end through
  the live PTY.

### Status (M3)

### Status (M3)
- All 6 M3 bites landed: buffer registry + `:bn/:bp/:b N`,
  `:ls` + status channel, window-tree skeleton, `:sp/:vsp`
  splits, Ctrl-w h/j/k/l navigation, `:q` cascade + per-window
  status + integration smoke.
- 659 .tcyr assertions across 14 suites + 11 PTY-driven
  end-to-end checks (5 from M1, 2 from M2, 4 from M3); all green.
- DCE binary: 226,064 B (M2 was 162,184 B; +63,880 B for
  registry, window tree, multi-window render, per-leaf status).
- M3 success criterion verified: three files open in two splits,
  navigate without losing state, `:q` cascades cleanly to exit.

### Status (M2)
- All 6 M2 bites landed: vyakarana dep + grammars, highlight
  module, lang detection, palette + ANSI render, main.cyr wiring
  + integration smoke, `.cyimrc` palette overrides.
- 467 .tcyr assertions across 12 suites + 7 PTY-driven end-to-end
  checks; all green.
- DCE binary: 162,184 B (M1 baseline 101,560 B; +60,624 B for
  vyakarana + 11 grammars + render highlighting + cyimrc).
- M2 success criterion: `cyim src/buffer.cyr` shows Cyrius
  highlighting matching vyakarana's reference output. Verified
  via the integration smoke's `ESC[38;5;141m` keyword-fg check.

### Added
- `src/buffer.cyr` — gap-buffer primitive: `buf_new`, `buf_len`, `buf_cap`,
  `buf_gap`, `buf_cursor`, `buf_get`, `buf_move`, `buf_grow`,
  `buf_insert_byte`, `buf_insert`, `buf_delete_left`, `buf_delete_right`.
  32-byte heap header `{data, gap_start, gap_end, cap}`; doubles on growth;
  preserves cursor and content across realloc.
- `src/buffer.cyr` file I/O: `buf_load_file` (chunked read, auto-grows),
  `buf_save_file` (two-segment write — pre-gap + post-gap — so save does not
  mutate the cursor).
- `tests/buffer.tcyr` — 47 assertions covering empty-state, end/middle inserts,
  backspace + `x`, no-op edge cases at start/end, growth past initial capacity,
  and growth-with-cursor-mid-buffer.
- `tests/roundtrip.tcyr` — 23 assertions: end-cursor round-trip is
  byte-identical, mid-cursor round-trip exercises the two-segment write,
  missing-file returns -1 without touching the buffer, save-then-load
  preserves a 300-byte payload past initial capacity.
- `src/tty.cyr` — raw-mode TTY: `tty_apply_raw_flags` (pure flag-mask
  function on a 60-byte termios buffer), `tty_raw` / `tty_cooked` (TCGETS
  / TCSETS via ioctl, gated to `CYRIUS_TARGET_LINUX`, captures cooked
  state so any exit path can restore), `tty_probe` (live diagnostic),
  ANSI helpers (`tty_alt_enter` / `_leave`, `tty_clear`,
  `tty_cursor_hide` / `_show` / `_home`, `tty_move(row, col)`,
  `tty_itoa`).
- `tests/tty.tcyr` — 37 assertions: 32-bit field load/store little-endian
  round-trip, raw-flag mask clears all five iflag bits + OPOST + ECHO /
  ICANON / IEXTEN / ISIG and forces CS8 while preserving bystander bits,
  VMIN=1 / VTIME=0 are forced, the mask is idempotent (fixed point), and
  `tty_itoa` formats 0 / 7 / 42 / 1024 correctly.
- `src/mode.cyr` — modal dispatch state machine: `editor_new(buf)`,
  `editor_dispatch(s, key)`, `editor_drive(s, keys, n, out_actions)`
  (headless agent-drive entry point). Three modes (NORMAL / INSERT /
  COMMAND); single-byte NORMAL keymap (`h j k l 0 $ w b G x i a A :`)
  via `map_u64`; INSERT and COMMAND fall through to literal-insert /
  cmdline-append by default with hard-coded specials for Esc / Enter /
  Backspace / DEL. Stable action-id enum with numbered groups so future
  actions land without renumbering. Multi-byte sequences (gg, dd, arrow
  escapes) deferred.
- `tests/dispatch.tcyr` — 57 assertions over 16 groups covering each
  motion, mode-default, every transition path, Backspace/DEL/Enter/LF
  equivalences, and an 8-key headless drive (`i H i Esc l : q Enter`)
  that asserts the full action sequence and final mode.
- `src/buffer.cyr` line/column queries: `buf_line_start`, `buf_line_end`,
  `buf_line_of`, `buf_line_count`, `buf_pos_of_line` (clamps past-end
  to last actual line in a single forward pass), `buf_col_of`. Vim
  convention: trailing `\n` is a line terminator, not a new empty line.
- `src/motion.cyr` — vi motions over the gap-buffer: `motion_left`,
  `_right`, `_up`, `_down`, `_line_start`, `_line_end`, `_word_fwd`,
  `_word_back`, `_file_end`, `_file_start`, plus `motion_cclass`
  (whitespace / word / punctuation classifier — vim-style
  iskeyword) and `motion_apply` which dispatches `ACT_MOVE_*` to the
  right handler and updates `buf_move`. j/k preserve column with
  clamp to target-line end. l/h respect line boundaries. w/b honor
  class transitions and skip whitespace runs. G lands on column 0
  of the last line (first-non-blank refinement deferred).
- `tests/motion.tcyr` — 87 assertions over 11 groups: line-count
  edge cases (empty / lone-`\n` / trailing-`\n`), line/col helpers
  on a 26-byte 3-line fixture, h/l line-boundary clamps, 0/$,
  j/k column-preservation with clamp on shorter lines, w across
  newlines, b across whitespace, G/gg, `motion_apply` end-to-end
  via the editor state, and "all motions on an empty buffer are
  safe no-ops".
- `src/insert.cyr` — INSERT-mode handlers: `insert_literal`,
  `insert_delete_left`, `insert_to_after` (vim `a`: cursor +1
  clamped to buf_len), `insert_to_line_end` (vim `A`: cursor →
  line's `\n` or buf_len; empty lines stay put),
  `insert_to_normal` (vim Esc: cursor steps back one within line
  bounds), and `insert_apply(s, action, key)` which silently
  no-ops on non-INSERT actions.
- `src/driver.cyr` — `editor_step(s, key)` (the canonical
  consume-one-byte function: dispatch + insert_apply +
  motion_apply) and `editor_run(s, keys, n)` (the headless
  agent-drive entry point — same code path the TTY consumer
  takes).
- `tests/insert.tcyr` — 39 assertions over 10 groups including
  unit-level handler invariants, `insert_apply` routing, and four
  end-to-end `editor_run` drives covering `iHello<Esc>` (Esc
  step-back lands cursor on 'o'), `iHello<Esc>$a World<Esc>` to
  build "Hello Wor" via mode round-trip, backspace inside INSERT
  (DEL and ^H both work), and motion+insert mix that prepends
  "hello " before "world".
- `src/buffer.cyr` — `buf_clear` (drop logical content; capacity
  preserved).
- `src/mode.cyr` — `EditorState` grew from 24 → 64 bytes:
  `cmdbuf` (gap-buffer for the `:cmd` line, allocated in
  `editor_new`), `modified`, `quit`, `last_error`, `file_path`.
  Accessors `editor_cmdbuf`, `editor_modified`, `editor_quit`,
  `editor_last_error`, `editor_file_path`, plus paired
  `editor_set_*`. Error-code constants `ERR_NONE`, `ERR_DIRTY`,
  `ERR_NO_FILE_NAME`, `ERR_FILE_NOT_FOUND`, `ERR_SAVE_FAILED`,
  `ERR_UNKNOWN_CMD`.
- `src/insert.cyr` — `insert_literal` and `insert_delete_left`
  now mark the buffer modified (delete only marks if a byte was
  actually removed, so a no-op at line 0 col 0 stays clean).
- `src/edit.cyr` — NORMAL-mode mutations: `edit_delete_right`
  (vim `x`) and `edit_apply` dispatch. New file isolates
  NORMAL-mode edits from INSERT-mode handlers; future `dd`,
  `yy`, change-operators land here.
- `src/command.cyr` — full COMMAND-mode surface: cmdbuf
  lifecycle (`command_reset`, `_append`, `_backspace`),
  parser (`command_execute` splits on first space; matches
  `q` / `q!` / `w` / `wq` / `e`), and per-command implementations
  with modified-flag tracking. `:q` refuses dirty (sets
  `ERR_DIRTY`); `:q!` always quits; `:w` saves and clears
  modified; `:w <path>` updates `file_path`; `:wq` chains; `:e`
  refuses dirty and `ERR_FILE_NOT_FOUND` on missing path.
- `src/driver.cyr` — `editor_step` chain extended to call
  `edit_apply` and `command_apply`; handlers remain mutually
  exclusive on action ids, so the chain stays trivial.
- `tests/command.tcyr` — 58 assertions over 16 groups: cmdbuf
  lifecycle, modified-flag invariants, every command's success
  + failure path (dirty, missing path, missing file, unknown),
  and four end-to-end `editor_run` drives including `:q!` from
  INSERT, `:w <path>` byte-checking the on-disk file, mid-cmdline
  backspace, and Esc-cancels-cmdline.
- `tests/dispatch.tcyr` updated to include `src/buffer.cyr`
  (the new `editor_new` allocates a cmdbuf via `buf_new`).
- `src/render.cyr` — TTY rendering: `render_line` (per-line
  scratch-buffered write with CRLF for raw-mode terminals;
  truncates at `cols`), `render_status` (mode tag + filename +
  modified flag, or `:cmdbuf` in COMMAND mode), `render_frame`
  (clear, walk lines, vim-style `~` for past-EOF rows, position
  cursor on bottom row in COMMAND mode and at line/col
  otherwise).
- `src/main.cyr` — full editor entry point. CLI shapes:
  `cyim [<file>]`, `cyim --version`, `cyim --help`,
  `cyim --probe`. Main loop reads one byte at a time, calls
  `editor_step`, exits when `editor_quit() == 1` or stdin EOF.
  Wraps the loop with `tty_alt_enter` / `tty_raw` on the way in
  and `tty_alt_leave` / `tty_cooked` on the way out.
- `tests/integration_smoke.py` — Python PTY harness that spawns
  cyim against a fixture file, drives recorded keystrokes through
  a real pseudo-terminal, and asserts on-disk file content. Five
  end-to-end checks: `:q` clean exit doesn't modify, `iEDIT<Esc>:wq`
  prepends "EDIT", `A!!<Esc>:wq` appends "!!" before `\n`, `xx:wq`
  deletes first two chars, dirty `:q` refused + `:q!` discards.

### Status
- M1 (gap-buffer + raw-mode TTY + modal dispatch) is complete.
  All 8 bites landed.
- 350 .tcyr assertions across 8 suites + 5 PTY-driven end-to-end
  checks; all green.
- DCE binary: 101,560 B (M0 was 57,728 B; +43,832 B for the
  full editor).

## [0.1.0] — 2026-04-25

### Added
- Initial project scaffold via `cyrius init` (Cyrius 5.7.1)
- Identity locked: sovereign VIM-inspired text editor, Cyrius-native, zero attack surface
- M0–M4 roadmap drafted (gap-buffer → vyakarana highlighting → multi-buffer → search/undo/config)
- Stdlib footprint chosen for modal-editor baseline (fs, hashmap, args, vec, string)
