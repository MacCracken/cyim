#!/bin/sh
# tests/cli_smoke.sh — interspersed-modifier smoke test for the
# agent-drive CLI surface (v1.1.1 walk-all-argv parser; v1.1.2 --batch;
# v1.1.3 duplicate-flag refusal + --grep literal regression; v1.1.4
# --grepfiles + --context=N + --replace-files[-all]; v1.2.0 --regex=
# on the four pattern verbs and --replace-files[-all]).
#
# v1.1.0 had a front-only modifier loop that bailed at the first
# non-flag argv slot, so flags appearing AFTER positionals were
# silently mis-parsed (treated as the FILE positional, or dropped
# entirely on --write). This script asserts the v1.1.1 walk-all-argv
# parser handles each shape correctly.
#
# Run: sh tests/cli_smoke.sh
# Exits 0 if all cases pass; non-zero with a per-case failure message
# on the first regression.

set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/build/cyim"

if [ ! -x "$BIN" ]; then
    echo "skip: $BIN not present (run 'cyrius build src/main.cyr build/cyim' first)"
    exit 0
fi

FIX=/tmp/cyim-cli-smoke.txt
WRITE_FIX=/tmp/cyim-cli-smoke-write.txt
PASS=0
FAIL=0

assert_rc() {
    desc="$1"
    expected="$2"
    actual="$3"
    if [ "$expected" = "$actual" ]; then
        PASS=$((PASS + 1))
    else
        FAIL=$((FAIL + 1))
        echo "FAIL: $desc — expected rc=$expected, got rc=$actual"
    fi
}

# Fresh fixture per run.
printf 'alpha\nbeta\nUNIQUE_TOKEN\ngamma\n' > "$FIX"

# Case 1 — modifier AFTER positionals on --replace (v1.1.0 → rc=3).
"$BIN" --replace 'UNIQUE_TOKEN' 'UNIQUE_TOKEN' --expect-1 "$FIX" >/dev/null 2>&1
assert_rc '--replace OLD NEW --expect-1 FILE' 0 $?

# Case 2 — --expect-N=<n> with equals after positionals (v1.1.0 → rc=3).
"$BIN" --replace 'UNIQUE_TOKEN' 'UNIQUE_TOKEN' --expect-N=1 "$FIX" >/dev/null 2>&1
assert_rc '--replace OLD NEW --expect-N=1 FILE' 0 $?

# Case 3 — --expect-N count mismatch must still fire on this path (exit 6).
"$BIN" --replace 'UNIQUE_TOKEN' 'UNIQUE_TOKEN' --expect-N=2 "$FIX" >/dev/null 2>&1
assert_rc '--replace OLD NEW --expect-N=2 FILE (count mismatch)' 6 $?

# Case 4 — --replace-all with --wc trailing (v1.1.0 silently dropped).
"$BIN" --replace-all 'beta' 'beta' --wc "$FIX" >/dev/null 2>&1
assert_rc '--replace-all OLD NEW --wc FILE' 0 $?

# Case 5 — --write FILE --wc=l (v1.1.0 dropped --wc=l silently).
printf 'one\ntwo\nthree\n' | "$BIN" --write "$WRITE_FIX" --wc=l >/dev/null 2>&1
assert_rc '--write FILE --wc=l' 0 $?

# Case 6 — flag interleaved between OLD and NEW (always supported, but
# regression-guard for the new walk-all parser).
"$BIN" --replace 'UNIQUE_TOKEN' --expect-1 'UNIQUE_TOKEN' "$FIX" >/dev/null 2>&1
assert_rc '--replace OLD --expect-1 NEW FILE' 0 $?

# Case 7 — extra positional must error (was silently consumed in v1.1.0).
"$BIN" --replace 'foo' 'bar' "$FIX" EXTRA_POS 2>/dev/null
assert_rc '--replace OLD NEW FILE EXTRA (extra positional)' 2 $?

# Case 8 — pre-fix regression check: original "modifiers all up front"
# shape must still work.
"$BIN" --replace --expect-1 'UNIQUE_TOKEN' 'UNIQUE_TOKEN' "$FIX" >/dev/null 2>&1
assert_rc '--replace --expect-1 OLD NEW FILE (front-loaded, regression)' 0 $?

# Case 9 — --write all-front shape regression check.
printf 'x\n' | "$BIN" --write --wc=l "$WRITE_FIX" >/dev/null 2>&1
assert_rc '--write --wc=l FILE (front-loaded, regression)' 0 $?

# Case 10 — bad --expect-N value still rejected.
"$BIN" --replace 'foo' 'bar' --expect-N=abc "$FIX" 2>/dev/null
assert_rc '--replace OLD NEW --expect-N=abc FILE (bad N)' 2 $?


# ── --batch (introduced in v1.1.2) ──────────────────────────────────
BATCH_FIX=/tmp/cyim-cli-smoke-batch.txt

# Case 11 — single OLD/NEW pair from stdin.
printf 'alpha\nbeta\nUNIQUE_TOKEN\ngamma\n' > "$BATCH_FIX"
printf 'UNIQUE_TOKEN\0NEW_TOKEN\0' | "$BIN" --batch "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch FILE (single pair)' 0 $?

# Case 12 — multi-pair sequential, each unique.
printf 'one\ntwo\nthree\n' > "$BATCH_FIX"
printf 'one\0ONE\0two\0TWO\0three\0THREE\0' | "$BIN" --batch "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch FILE (3 sequential pairs)' 0 $?

# Case 13 — non-unique OLD without --all → exit 5, file UNTOUCHED.
printf 'foo\nbar\nfoo\n' > "$BATCH_FIX"
printf 'foo\0FOO\0' | "$BIN" --batch "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch FILE (non-unique OLD without --all)' 5 $?
EXPECTED='foo
bar
foo'
ACTUAL=$(cat "$BATCH_FIX")
if [ "$EXPECTED" = "$ACTUAL" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --batch atomicity (file changed despite exit 5)"
fi

# Case 14 — non-unique OLD with --all succeeds.
printf 'foo\0FOO\0' | "$BIN" --batch --all "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch --all FILE (non-unique OLD)' 0 $?

# Case 15 — pair K's OLD missing → exit 4, file UNTOUCHED.
printf 'a\nb\nc\n' > "$BATCH_FIX"
printf 'a\0A\0NOPE\0X\0' | "$BIN" --batch "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch FILE (pair-2 OLD missing)' 4 $?
ACTUAL=$(cat "$BATCH_FIX")
EXPECTED='a
b
c'
if [ "$EXPECTED" = "$ACTUAL" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --batch atomicity (mid-batch failure modified file)"
fi

# Case 16 — empty stdin rejected.
: | "$BIN" --batch "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch FILE (empty stdin)' 2 $?

# Case 17 — odd token count rejected.
printf 'a\0b\0c\0' | "$BIN" --batch "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch FILE (odd token count)' 2 $?

# Case 18 — missing trailing NUL rejected.
printf 'a\0b' | "$BIN" --batch "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch FILE (missing trailing NUL)' 2 $?

# Case 19 — empty OLD rejected.
printf '\0NEW\0' | "$BIN" --batch "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch FILE (empty OLD)' 2 $?

# Case 20 — --expect post-save assertion (success).
printf 'alpha\nbeta\n' > "$BATCH_FIX"
printf 'alpha\0AAA\0' | "$BIN" --batch --expect=AAA "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch --expect=PAT FILE (present)' 0 $?

# Case 21 — --expect post-save miss → exit 6.
printf 'alpha\nbeta\n' > "$BATCH_FIX"
printf 'alpha\0AAA\0' | "$BIN" --batch --expect=NOSUCH "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch --expect=PAT FILE (miss)' 6 $?

# Case 22 — --expect-not present after batch → exit 6.
printf 'alpha\nbeta\n' > "$BATCH_FIX"
printf 'alpha\0AAA\0' | "$BIN" --batch --expect-not=AAA "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch --expect-not=PAT FILE (present)' 6 $?

# Case 23 — interspersed modifiers + positional (parser shape).
printf 'x\ny\n' > "$BATCH_FIX"
printf 'x\0X\0' | "$BIN" --batch "$BATCH_FIX" --wc=l --all >/dev/null 2>&1
assert_rc '--batch FILE --wc=l --all (interleaved)' 0 $?

# Case 24 — extra positional rejected.
printf 'x\nz\n' > "$BATCH_FIX"
printf 'x\0X\0' | "$BIN" --batch "$BATCH_FIX" EXTRA 2>/dev/null
assert_rc '--batch FILE EXTRA (extra positional)' 2 $?

# Case 25 — newlines / em-dash inside OLD and NEW round-trip cleanly.
printf 'before\nold line — keep\nafter\n' > "$BATCH_FIX"
printf 'old line — keep\0new line — kept\0' | "$BIN" --batch "$BATCH_FIX" >/dev/null 2>&1
assert_rc '--batch FILE (multi-byte unicode in pair)' 0 $?
GREP_HIT=$("$BIN" --grep 'new line — kept' "$BATCH_FIX")
if [ -n "$GREP_HIT" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --batch unicode round-trip (substituted text not present)"
fi

# ── duplicate-flag refusal (introduced in v1.1.3) ──────────────────
# Modifier flags occupy single scalar slots in the parser. v1.1.2 and
# earlier silently last-won when a flag appeared twice; v1.1.3 refuses
# with exit 2 and a stderr "duplicate flag: --NAME" message.
#
# Family grouping (a duplicate within any family trips the check):
#   --expect= and --expect-not=     (post-save assertion, --write/--batch)
#   --expect-N= and --expect-1      (count assertion, --replace[-all])
#   --wc / --wc=l / --wc=long       (wc-on-success modifier)
#   --all                           (--batch global mode)

# Case 26 — duplicate --expect= on --write.
printf 'x\n' | "$BIN" --write --expect=foo --expect=bar "$WRITE_FIX" 2>/dev/null
assert_rc '--write --expect=foo --expect=bar (duplicate --expect)' 2 $?

# Case 27 — --expect= and --expect-not= collide on the same scalar slot.
printf 'x\n' | "$BIN" --write --expect=foo --expect-not=bar "$WRITE_FIX" 2>/dev/null
assert_rc '--write --expect=foo --expect-not=bar (cross-family duplicate)' 2 $?

# Case 28 — duplicate --expect-1 on --replace.
printf 'alpha\nbeta\nUNIQUE_TOKEN\ngamma\n' > "$FIX"
"$BIN" --replace 'UNIQUE_TOKEN' 'NEW_TOKEN' --expect-1 --expect-1 "$FIX" 2>/dev/null
assert_rc '--replace --expect-1 --expect-1 (duplicate --expect-1)' 2 $?

# Case 29 — --expect-1 and --expect-N= collide on the same scalar slot.
"$BIN" --replace 'UNIQUE_TOKEN' 'NEW_TOKEN' --expect-1 --expect-N=2 "$FIX" 2>/dev/null
assert_rc '--replace --expect-1 --expect-N=2 (cross-family duplicate)' 2 $?

# Case 30 — duplicate --wc on --write.
printf 'x\n' | "$BIN" --write --wc --wc "$WRITE_FIX" 2>/dev/null
assert_rc '--write --wc --wc (duplicate --wc)' 2 $?

# Case 31 — duplicate --all on --batch.
printf 'foo\nbar\nfoo\n' > "$BATCH_FIX"
printf 'foo\0FOO\0' | "$BIN" --batch --all --all "$BATCH_FIX" 2>/dev/null
assert_rc '--batch --all --all (duplicate --all)' 2 $?

# ── --grep literal-substring assertion (clarified in v1.1.3) ────────
# --grep PATTERN treats PATTERN as a literal byte sequence; regex
# metacharacters (^, $, ., *, etc.) are not special. v1.1.3 added
# "literal substring, not regex" to --help; this case asserts the
# actual byte-for-byte matching behavior so any future regex creep
# would regress here loudly.

# Case 32 — '^foo' is a literal byte sequence: matches the line that
# *contains* literal '^foo', NOT a line containing only 'foo'. A
# regex flavor that treats '^' as a line anchor would invert the hits.
GREP_FIX=/tmp/cyim-cli-smoke-grep.txt
printf 'plain foo here\n^foo at start\nbaseline\n' > "$GREP_FIX"
GREP_OUT=$("$BIN" --grep '^foo' "$GREP_FIX" 2>/dev/null)
HIT_LITERAL=0
HIT_PLAIN=0
case "$GREP_OUT" in *":2:^foo at start"*) HIT_LITERAL=1 ;; esac
case "$GREP_OUT" in *":1:plain foo here"*) HIT_PLAIN=1 ;; esac
if [ "$HIT_LITERAL" = "1" ] && [ "$HIT_PLAIN" = "0" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --grep '^foo' literal: expected hit on line 2, no hit on line 1; got:"
    echo "$GREP_OUT"
fi
rm -f "$GREP_FIX"

# ── v1.1.4 — --grepfiles, --context=N, --replace-files[-all] ────────
# v1.1.4 splits the bundled grep-surface expansion: --grepfiles (multi-
# file grep) + --context=N (grep -C-shaped context windows) ship ahead
# of the upstream-gated --regex= modifier (still gated on the cyrius
# stdlib NFA module before 5.7.x EOL). --replace-files[-all] ships
# alongside as a dogfood-driven addition that closes the friction of
# constructing multi-line OLD/NEW through argv or NUL-separated stdin.
GF1=/tmp/cyim-cli-smoke-gf1.txt
GF2=/tmp/cyim-cli-smoke-gf2.txt
GREPFIX=/tmp/cyim-cli-smoke-gctx.txt

# Case 33 — --grepfiles match across two files (exit 0, FILE:N:LINE
# disambiguates per file).
printf 'a\nfoo here\nb\n' > "$GF1"
printf 'c\nd\nfoo there\n' > "$GF2"
GF_OUT=$("$BIN" --grepfiles foo "$GF1" "$GF2" 2>&1)
GF_RC=$?
assert_rc '--grepfiles PAT FILE1 FILE2 (matches in both)' 0 $GF_RC
HIT_F1=0; HIT_F2=0
case "$GF_OUT" in *"$GF1:2:foo here"*) HIT_F1=1 ;; esac
case "$GF_OUT" in *"$GF2:3:foo there"*) HIT_F2=1 ;; esac
if [ "$HIT_F1" = "1" ] && [ "$HIT_F2" = "1" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --grepfiles output missing per-file FILE:N:LINE; got:"
    echo "$GF_OUT"
fi

# Case 34 — --grepfiles no match anywhere (exit 1, grep convention).
printf 'a\nb\nc\n' > "$GF1"
printf 'd\ne\nf\n' > "$GF2"
"$BIN" --grepfiles XYZNONESUCH "$GF1" "$GF2" >/dev/null 2>&1
assert_rc '--grepfiles PAT FILE1 FILE2 (no matches)' 1 $?

# Case 35 — --grepfiles missing FILE (exit 3, fail-fast on first miss).
"$BIN" --grepfiles foo "$GF1" /tmp/cyim-cli-smoke-NONEXISTENT 2>/dev/null
assert_rc '--grepfiles FILE missing (exit 3)' 3 $?

# Case 36 — --grep --context=1 emits before+after lines with `-`
# separators (FILE-N-LINE for context, FILE:N:LINE for match).
printf 'one\ntwo\nMATCH\nthree\nfour\n' > "$GREPFIX"
CTX_OUT=$("$BIN" --grep --context=1 MATCH "$GREPFIX" 2>&1)
assert_rc '--grep --context=1 MATCH FILE' 0 $?
HIT_CTX_PRE=0; HIT_CTX_MATCH=0; HIT_CTX_POST=0
case "$CTX_OUT" in *"$GREPFIX-2-two"*) HIT_CTX_PRE=1 ;; esac
case "$CTX_OUT" in *"$GREPFIX:3:MATCH"*) HIT_CTX_MATCH=1 ;; esac
case "$CTX_OUT" in *"$GREPFIX-4-three"*) HIT_CTX_POST=1 ;; esac
if [ "$HIT_CTX_PRE" = "1" ] && [ "$HIT_CTX_MATCH" = "1" ] && [ "$HIT_CTX_POST" = "1" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --grep --context=1 missing pre/match/post; got:"
    echo "$CTX_OUT"
fi

# Case 37 — overlapping windows merge: matches at lines 2,4 with N=2
# emit one continuous run, no `--` separator between them.
printf 'a\nMATCH\nb\nMATCH\nc\nd\n' > "$GREPFIX"
OVERLAP_OUT=$("$BIN" --grep --context=2 MATCH "$GREPFIX" 2>&1)
HAS_SEP=0
case "$OVERLAP_OUT" in *"--"*) HAS_SEP=1 ;; esac
if [ "$HAS_SEP" = "0" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --context=2 overlapping windows should merge (no -- separator); got:"
    echo "$OVERLAP_OUT"
fi

# Case 38 — non-adjacent groups get a `--` separator between them.
printf 'a\nMATCH\nb\nc\nd\nMATCH\ne\n' > "$GREPFIX"
SEP_OUT=$("$BIN" --grep --context=1 MATCH "$GREPFIX" 2>&1)
HAS_SEP=0
case "$SEP_OUT" in *"
--
"*) HAS_SEP=1 ;; esac
if [ "$HAS_SEP" = "1" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --context=1 non-adjacent groups should emit -- separator; got:"
    echo "$SEP_OUT"
fi

# Case 39 — --context=0 must produce identical output to omitting the
# flag (back-compat regression guard).
printf 'a\nMATCH\nb\nMATCH\nc\n' > "$GREPFIX"
PLAIN_OUT=$("$BIN" --grep MATCH "$GREPFIX" 2>&1)
ZERO_OUT=$("$BIN" --grep --context=0 MATCH "$GREPFIX" 2>&1)
if [ "$PLAIN_OUT" = "$ZERO_OUT" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --context=0 should match no-flag output bytes-for-bytes"
    echo "  no-flag: $PLAIN_OUT"
    echo "  ctx=0:   $ZERO_OUT"
fi

# Case 40 — --context=<non-int> usage error (exit 2).
"$BIN" --grep --context=abc MATCH "$GREPFIX" 2>/dev/null
assert_rc '--grep --context=abc (bad N)' 2 $?

# Case 41 — duplicate --context refused (mirrors v1.1.3 dup-flag pattern).
"$BIN" --grep --context=1 --context=2 MATCH "$GREPFIX" 2>/dev/null
assert_rc '--grep --context=1 --context=2 (duplicate)' 2 $?

# Case 42 — --grepfiles --context=N puts a `--` separator between files
# (matches `grep -n -C N`'s cross-file behavior).
printf 'a\nMATCH\nb\n' > "$GF1"
printf 'c\nMATCH\nd\n' > "$GF2"
GF_CTX_OUT=$("$BIN" --grepfiles --context=1 MATCH "$GF1" "$GF2" 2>&1)
HAS_SEP=0
case "$GF_CTX_OUT" in *"
--
"*) HAS_SEP=1 ;; esac
if [ "$HAS_SEP" = "1" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --grepfiles --context=1 should emit -- between files; got:"
    echo "$GF_CTX_OUT"
fi

rm -f "$GF1" "$GF2" "$GREPFIX"

# ── v1.1.4 — --replace-files / --replace-files-all ──────────────────
# Dogfood-driven: closes the friction of constructing multi-line OLD/NEW
# through argv (shell-escape pain) or NUL-separated stdin (--batch
# stream construction). Same modifier surface as --replace[-all]; reads
# OLD and NEW from named files.
RF_TARGET=/tmp/cyim-cli-smoke-rftgt.txt
RF_OLD=/tmp/cyim-cli-smoke-rfold.txt
RF_NEW=/tmp/cyim-cli-smoke-rfnew.txt

# Case 43 — multi-line OLD/NEW round-trip through file paths.
printf 'header\nblock A\nblock B\nblock C\nfooter\n' > "$RF_TARGET"
printf 'block A\nblock B\nblock C' > "$RF_OLD"
printf 'NEW1\nNEW2\nNEW3\nNEW4' > "$RF_NEW"
"$BIN" --replace-files "$RF_OLD" "$RF_NEW" "$RF_TARGET" >/dev/null 2>&1
assert_rc '--replace-files OLD_FILE NEW_FILE FILE (multi-line)' 0 $?
EXPECTED='header
NEW1
NEW2
NEW3
NEW4
footer'
ACTUAL=$(cat "$RF_TARGET")
if [ "$EXPECTED" = "$ACTUAL" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --replace-files content mismatch"
    echo "  expected:"; printf '%s\n' "$EXPECTED"
    echo "  actual:"; printf '%s\n' "$ACTUAL"
fi

# Case 44 — --replace-files OLD_FILE empty (exit 2).
: > "$RF_OLD"
"$BIN" --replace-files "$RF_OLD" "$RF_NEW" "$RF_TARGET" 2>/dev/null
assert_rc '--replace-files OLD_FILE empty' 2 $?

# Case 45 — --replace-files OLD_FILE missing (exit 3).
"$BIN" --replace-files /tmp/cyim-cli-smoke-NONEXISTENT-OLD "$RF_NEW" "$RF_TARGET" 2>/dev/null
assert_rc '--replace-files OLD_FILE missing' 3 $?

# Case 46 — --replace-files OLD not unique without -all (exit 5).
printf 'foo\nbar\nfoo\n' > "$RF_TARGET"
printf 'foo' > "$RF_OLD"
printf 'BAR' > "$RF_NEW"
"$BIN" --replace-files "$RF_OLD" "$RF_NEW" "$RF_TARGET" 2>/dev/null
assert_rc '--replace-files OLD non-unique (without -all)' 5 $?

# Case 47 — --replace-files-all succeeds where --replace-files exits 5.
"$BIN" --replace-files-all "$RF_OLD" "$RF_NEW" "$RF_TARGET" >/dev/null 2>&1
assert_rc '--replace-files-all OLD non-unique' 0 $?
ACTUAL=$(cat "$RF_TARGET")
EXPECTED='BAR
bar
BAR'
if [ "$EXPECTED" = "$ACTUAL" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --replace-files-all all-occurrence substitution"
fi

# Case 48 — --replace-files --expect-1 mismatch returns 6 before
# touching FILE (delegates to run_replace's pre-substitution check).
printf 'a\nb\na\n' > "$RF_TARGET"
printf 'a' > "$RF_OLD"
printf 'A' > "$RF_NEW"
"$BIN" --replace-files --expect-1 "$RF_OLD" "$RF_NEW" "$RF_TARGET" 2>/dev/null
assert_rc '--replace-files --expect-1 (count mismatch)' 6 $?
ACTUAL=$(cat "$RF_TARGET")
EXPECTED='a
b
a'
if [ "$EXPECTED" = "$ACTUAL" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --replace-files atomicity (file changed despite exit 6)"
fi

# Case 49 — --replace-files --wc=l prints `<lines> <file>` to stdout.
printf 'one\ntwo\nthree\n' > "$RF_TARGET"
printf 'two' > "$RF_OLD"
printf 'TWO' > "$RF_NEW"
WC_OUT=$("$BIN" --replace-files --wc=l "$RF_OLD" "$RF_NEW" "$RF_TARGET" 2>&1)
assert_rc '--replace-files --wc=l' 0 $?
case "$WC_OUT" in
    "3 $RF_TARGET")
        PASS=$((PASS + 1))
        ;;
    *)
        FAIL=$((FAIL + 1))
        echo "FAIL: --replace-files --wc=l output: expected '3 $RF_TARGET', got '$WC_OUT'"
        ;;
esac

rm -f "$RF_TARGET" "$RF_OLD" "$RF_NEW"

rm -f "$BATCH_FIX"

# === v1.2.0 — --regex=<flavor> coverage ==============================
# `ere` is the only flavor in 1.2.0 (cyrius stdlib lib/regex.cyr Pike NFA);
# additional flavors (bre, re2, pcre, fuzzy, vim) ship via niyama and add
# more --regex= values to the parser arm without changing the surface.

REGEX_FIX=/tmp/cyim-cli-smoke-regex.txt
printf 'foo bar\nbaz qux\nfoobar123\nabc456def\n' > "$REGEX_FIX"

# Case 59 — --grep --regex=ere digit class.
OUT=$("$BIN" --grep --regex=ere '[0-9]+' "$REGEX_FIX" 2>&1)
assert_rc '--grep --regex=ere [0-9]+' 0 $?
case "$OUT" in
    *"$REGEX_FIX:3:foobar123"*"$REGEX_FIX:4:abc456def"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grep --regex=ere [0-9]+ output: '$OUT'" ;;
esac

# Case 60 — --grep --regex=ere alternation.
OUT=$("$BIN" --grep --regex=ere 'foo|qux' "$REGEX_FIX" 2>&1)
assert_rc '--grep --regex=ere foo|qux' 0 $?
case "$OUT" in
    *"foo bar"*"baz qux"*"foobar123"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grep --regex=ere foo|qux output: '$OUT'" ;;
esac

# Case 61 — --grep --regex=ere ^ anchor.
OUT=$("$BIN" --grep --regex=ere '^baz' "$REGEX_FIX" 2>&1)
assert_rc '--grep --regex=ere ^baz' 0 $?
case "$OUT" in
    *"$REGEX_FIX:2:baz qux"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grep --regex=ere ^baz output: '$OUT'" ;;
esac

# Case 62 — --grep WITHOUT --regex= treats `[0-9]+` as literal substring
# (regression guard against accidental regex-default flip).
"$BIN" --grep '[0-9]+' "$REGEX_FIX" >/dev/null 2>&1
assert_rc '--grep no --regex (literal default back-compat)' 1 $?

# Case 63 — --grep --regex=ere invalid pattern → exit 2.
"$BIN" --grep --regex=ere '[' "$REGEX_FIX" >/dev/null 2>&1
assert_rc '--grep --regex=ere invalid pattern' 2 $?

# Case 64 — --grep --regex=foobar unknown flavor → exit 2.
# (v1.3.0: pcre is now a real flavor; use a deliberately fake name
# so the unknown-flavor parser arm stays exercised.)
"$BIN" --grep --regex=foobar 'foo' "$REGEX_FIX" >/dev/null 2>&1
assert_rc '--grep --regex=foobar unknown flavor' 2 $?

# Case 65 — --grep --regex= (missing flavor) → exit 2.
"$BIN" --grep --regex= 'foo' "$REGEX_FIX" >/dev/null 2>&1
assert_rc '--grep --regex= missing flavor' 2 $?

# Case 66 — duplicate --regex= → exit 2.
"$BIN" --grep --regex=ere --regex=ere 'foo' "$REGEX_FIX" >/dev/null 2>&1
assert_rc '--grep duplicate --regex' 2 $?

# Case 67 — --grepfiles --regex=ere over multiple files.
REGEX_FIX2=/tmp/cyim-cli-smoke-regex2.txt
printf 'apple\norange456\n' > "$REGEX_FIX2"
OUT=$("$BIN" --grepfiles --regex=ere '[0-9]+' "$REGEX_FIX" "$REGEX_FIX2" 2>&1)
assert_rc '--grepfiles --regex=ere multi-file' 0 $?
case "$OUT" in
    *"$REGEX_FIX:3:foobar123"*"$REGEX_FIX2:2:orange456"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grepfiles --regex=ere multi-file output: '$OUT'" ;;
esac

# Case 68 — --replace --regex=ere unique digit-class match.
REGEX_REPLACE=/tmp/cyim-cli-smoke-regex-replace.txt
printf 'value=42\n' > "$REGEX_REPLACE"
"$BIN" --replace --regex=ere '[0-9]+' 'XXX' "$REGEX_REPLACE" >/dev/null 2>&1
assert_rc '--replace --regex=ere unique' 0 $?
ACTUAL=$(cat "$REGEX_REPLACE")
if [ "$ACTUAL" = 'value=XXX' ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1)); echo "FAIL: --replace --regex=ere result: '$ACTUAL'"
fi

# Case 69 — --replace-all --regex=ere multi-occurrence.
printf 'a1 b22 c333\n' > "$REGEX_REPLACE"
"$BIN" --replace-all --regex=ere '[0-9]+' 'N' "$REGEX_REPLACE" >/dev/null 2>&1
assert_rc '--replace-all --regex=ere multi' 0 $?
ACTUAL=$(cat "$REGEX_REPLACE")
if [ "$ACTUAL" = 'aN bN cN' ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1)); echo "FAIL: --replace-all --regex=ere result: '$ACTUAL'"
fi

# Case 70 — --replace --regex=ere --expect-1 (composition).
printf 'one=1\ntwo=2\n' > "$REGEX_REPLACE"
"$BIN" --replace --regex=ere '^one=' 'first=' --expect-1 "$REGEX_REPLACE" >/dev/null 2>&1
assert_rc '--replace --regex=ere --expect-1' 0 $?

# Case 71 — --replace-files --regex=ere — file-sourced OLD pattern.
REGEX_OLD=/tmp/cyim-cli-smoke-regex-old.txt
REGEX_NEW=/tmp/cyim-cli-smoke-regex-new.txt
printf '[0-9]+' > "$REGEX_OLD"
printf 'NUM' > "$REGEX_NEW"
printf 'count=42\n' > "$REGEX_REPLACE"
"$BIN" --replace-files --regex=ere "$REGEX_OLD" "$REGEX_NEW" "$REGEX_REPLACE" >/dev/null 2>&1
assert_rc '--replace-files --regex=ere file-sourced pattern' 0 $?
ACTUAL=$(cat "$REGEX_REPLACE")
if [ "$ACTUAL" = 'count=NUM' ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1)); echo "FAIL: --replace-files --regex=ere result: '$ACTUAL'"
fi

# Case 72 — --replace-files-all --regex=ere — file-sourced + multi-occurrence.
printf 'a1 b2 c3\n' > "$REGEX_REPLACE"
"$BIN" --replace-files-all --regex=ere "$REGEX_OLD" "$REGEX_NEW" "$REGEX_REPLACE" >/dev/null 2>&1
assert_rc '--replace-files-all --regex=ere multi' 0 $?
ACTUAL=$(cat "$REGEX_REPLACE")
if [ "$ACTUAL" = 'aNUM bNUM cNUM' ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1)); echo "FAIL: --replace-files-all --regex=ere result: '$ACTUAL'"
fi

# Case 73 — --grep --regex=ere --context=1 (composition with --context).
OUT=$("$BIN" --grep --regex=ere --context=1 '^baz' "$REGEX_FIX" 2>&1)
assert_rc '--grep --regex=ere --context=1' 0 $?
case "$OUT" in
    *"$REGEX_FIX-1-foo bar"*"$REGEX_FIX:2:baz qux"*"$REGEX_FIX-3-foobar123"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grep --regex=ere --context=1 output: '$OUT'" ;;
esac

# Case 74 — --replace-all --regex=ere --wc=l (composition with --wc).
printf 'a1\nb22\nc333\n' > "$REGEX_REPLACE"
WC_OUT=$("$BIN" --replace-all --regex=ere '[0-9]+' 'N' --wc=l "$REGEX_REPLACE" 2>&1)
assert_rc '--replace-all --regex=ere --wc=l' 0 $?
case "$WC_OUT" in
    "3 $REGEX_REPLACE") PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --replace-all --regex=ere --wc=l output: expected '3 $REGEX_REPLACE', got '$WC_OUT'" ;;
esac

# === v1.3.0 — niyama flavor expansion ================================
# bre / re2 / pcre / vim wired through niyama (folded into cyrius
# stdlib at 5.9.0). One end-to-end case per engine on the most
# distinctive idiom for that flavor, plus a --replace-all roundtrip
# proving the substitute path threads flavor correctly. Plus a
# fuzzy-deferred gate (parses but exits 2 with a v1.3.1 message).

REGEX_FIX_3=/tmp/cyim-cli-smoke-regex-v130.txt
printf 'foo123\nbar456\nbaz789\n' > "$REGEX_FIX_3"

# Case 75 — --grep --regex=bre POSIX-BRE digit class with explicit
# repeat (\+ is GNU extension, not POSIX-BRE — proves we're really
# running BRE semantics, not falling through to ERE).
OUT=$("$BIN" --grep --regex=bre '[0-9][0-9]*' "$REGEX_FIX_3" 2>&1)
assert_rc '--grep --regex=bre [0-9][0-9]*' 0 $?
case "$OUT" in
    *"foo123"*"bar456"*"baz789"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grep --regex=bre output: '$OUT'" ;;
esac

# Case 76 — --grep --regex=re2 (RE2 syntax: + quantifier supported).
OUT=$("$BIN" --grep --regex=re2 '[0-9]+' "$REGEX_FIX_3" 2>&1)
assert_rc '--grep --regex=re2 [0-9]+' 0 $?
case "$OUT" in
    *"foo123"*"bar456"*"baz789"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grep --regex=re2 output: '$OUT'" ;;
esac

# Case 77 — --grep --regex=pcre with PCRE-only \d shorthand (proves
# we're running PCRE, not ERE — \d isn't an ERE class).
OUT=$("$BIN" --grep --regex=pcre '\d+' "$REGEX_FIX_3" 2>&1)
assert_rc '--grep --regex=pcre \d+' 0 $?
case "$OUT" in
    *"foo123"*"bar456"*"baz789"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grep --regex=pcre \\d+ output: '$OUT'" ;;
esac

# Case 78 — --grep --regex=vim with vim's \+ quantifier (default
# magic mode). Proves vim flavor compiles vim-specific syntax.
OUT=$("$BIN" --grep --regex=vim '[0-9]\+' "$REGEX_FIX_3" 2>&1)
assert_rc '--grep --regex=vim [0-9]\+' 0 $?
case "$OUT" in
    *"foo123"*"bar456"*"baz789"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grep --regex=vim output: '$OUT'" ;;
esac

# Case 79 — --replace-all --regex=pcre (substitute path through new
# flavor — _cli_substitute_regex flavor dispatch).
REGEX_RW=/tmp/cyim-cli-smoke-regex-v130-rw.txt
printf 'a1b2c3\n' > "$REGEX_RW"
"$BIN" --replace-all --regex=pcre '\d' 'N' "$REGEX_RW" >/dev/null 2>&1
assert_rc '--replace-all --regex=pcre \d' 0 $?
RW_GOT=$(cat "$REGEX_RW")
case "$RW_GOT" in
    "aNbNcN") PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --replace-all --regex=pcre \\d got: '$RW_GOT'" ;;
esac

# Case 80 — --replace --regex=re2 with --expect-1 (count_matches
# flavor dispatch — proves the unique-check path threads flavor).
printf 'one ONE one\n' > "$REGEX_RW"
"$BIN" --replace --regex=re2 'ONE' 'TWO' --expect-1 "$REGEX_RW" >/dev/null 2>&1
assert_rc '--replace --regex=re2 --expect-1' 0 $?
RW_GOT=$(cat "$REGEX_RW")
case "$RW_GOT" in
    "one TWO one") PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --replace --regex=re2 --expect-1 got: '$RW_GOT'" ;;
esac

# Case 81 — --grep --regex=fuzzy basic exact match (zero edits).
# (v1.3.1: fuzzy is shipped — niyama_fuzzy_compile + cstring-offset
# pseudo-_search_at + plen-approximation _group_end. v1.3.0's
# "deferred" assertion repurposed for typo-tolerance below.)
OUT=$("$BIN" --grep --regex=fuzzy 'foo' "$REGEX_FIX_3" 2>&1)
assert_rc '--grep --regex=fuzzy foo (exact)' 0 $?
case "$OUT" in
    *"foo123"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grep --regex=fuzzy foo output: '$OUT'" ;;
esac

# Case 82 — --regex=bre invalid pattern (unbalanced bracket) → exit 2.
"$BIN" --grep --regex=bre '[' "$REGEX_FIX_3" >/dev/null 2>&1
assert_rc '--grep --regex=bre invalid pattern' 2 $?

# Case 83 — --grepfiles --regex=pcre across multiple files
# (cross-engine × multi-file composition).
REGEX_FIX_3B=/tmp/cyim-cli-smoke-regex-v130-b.txt
printf 'no digits here\n' > "$REGEX_FIX_3B"
OUT=$("$BIN" --grepfiles --regex=pcre '\d+' "$REGEX_FIX_3" "$REGEX_FIX_3B" 2>&1)
assert_rc '--grepfiles --regex=pcre across files' 0 $?
case "$OUT" in
    *"$REGEX_FIX_3:1:foo123"*"$REGEX_FIX_3:3:baz789"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grepfiles --regex=pcre output: '$OUT'" ;;
esac

# Case 84 — --replace-files --regex=vim (file-sourced OLD/NEW × niyama
# vim flavor). Proves --regex= threads through the file-sourced verb
# path identically to argv-sourced.
REGEX_OLD_3=/tmp/cyim-cli-smoke-regex-v130-old.txt
REGEX_NEW_3=/tmp/cyim-cli-smoke-regex-v130-new.txt
printf '[0-9]\+' > "$REGEX_OLD_3"
printf 'NUM' > "$REGEX_NEW_3"
printf 'a1b2\n' > "$REGEX_RW"
"$BIN" --replace-all --regex=vim "$(cat "$REGEX_OLD_3")" "$(cat "$REGEX_NEW_3")" "$REGEX_RW" >/dev/null 2>&1
assert_rc '--replace-all --regex=vim [0-9]\+' 0 $?
RW_GOT=$(cat "$REGEX_RW")
case "$RW_GOT" in
    "aNUMbNUM") PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --replace-all --regex=vim got: '$RW_GOT'" ;;
esac

rm -f "$REGEX_FIX_3" "$REGEX_FIX_3B" "$REGEX_RW" "$REGEX_OLD_3" "$REGEX_NEW_3"

# === v1.3.1 — fuzzy flavor =====================================
# niyama_fuzzy via cstring-offset pseudo-`_search_at` and the plen
# approximation for `_group_end`. Default max_edits=2 (niyama default).
# Substitute path is bounded-imperfect on insert/delete edits — the
# replaced span is `plen` not the actual matched span. Tests cover
# the well-defined surfaces (exact, single-substitution edit, count)
# and the substitute-path roundtrip; deletion-edit corner cases
# documented in CHANGELOG v1.3.1 § Notes are NOT asserted because
# their precise output is part of the "tighten later" surface.

FZ=/tmp/cyim-cli-smoke-fuzzy.txt

# Case 85 — --grep --regex=fuzzy single-edit substitution match.
# "fop" within distance 1 of "foo" → all foo-prefixed lines hit.
printf 'foo\nfop\nbar\nfoot\n' > "$FZ"
OUT=$("$BIN" --grep --regex=fuzzy 'foo' "$FZ" 2>&1)
assert_rc '--grep --regex=fuzzy foo (1-edit substitution)' 0 $?
case "$OUT" in
    *"$FZ:1:foo"*"$FZ:2:fop"*"$FZ:4:foot"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grep --regex=fuzzy 1-edit output: '$OUT'" ;;
esac

# Case 86 — --grep --regex=fuzzy beyond distance: 'xyz' too far
# from any line content (default k=2) → exit 1.
"$BIN" --grep --regex=fuzzy 'xyz' "$FZ" >/dev/null 2>&1
assert_rc '--grep --regex=fuzzy xyz (no match)' 1 $?

# Case 87 — --replace-all --regex=fuzzy substitute-path roundtrip.
# v1.3.2: tight span search via _fuzzy_span_end picks min-L on tied
# distances. For input "fop" with pattern "foo", L=2 ("fo", d=1
# insertion) ties L=3 ("fop", d=1 substitution); min-L wins so only
# "fo" is replaced, "p" stays. v1.3.1 used plen approximation
# (always L=3) and would collapse to "X". This case asserts the
# new (tighter) semantics.
printf 'foo\nfop\n' > "$FZ"
"$BIN" --replace-all --regex=fuzzy 'foo' 'X' "$FZ" >/dev/null 2>&1
assert_rc '--replace-all --regex=fuzzy substitute' 0 $?
RW_GOT=$(cat "$FZ")
case "$RW_GOT" in
    *"X"*"Xp"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --replace-all --regex=fuzzy got: '$RW_GOT'" ;;
esac

# Case 87b — --replace-all --regex=fuzzy with --fuzzy-edits=0 forces
# exact-match fuzzy: only literal 'foo' lines replaced, 'fop' stays.
# Proves the v1.3.2 --fuzzy-edits knob threads through and that
# k=0 distinguishes from "user didn't specify --fuzzy-edits"
# (which would default to niyama's k=2).
printf 'foo\nfop\n' > "$FZ"
"$BIN" --replace-all --regex=fuzzy --fuzzy-edits=0 'foo' 'X' "$FZ" >/dev/null 2>&1
assert_rc '--replace-all --regex=fuzzy --fuzzy-edits=0' 0 $?
RW_GOT=$(cat "$FZ")
case "$RW_GOT" in
    *"X"*"fop"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --replace-all --regex=fuzzy --fuzzy-edits=0 got: '$RW_GOT'" ;;
esac

# Case 87c — --fuzzy-edits without --regex=fuzzy must reject
# (parser-level pairing requirement, exit 2).
"$BIN" --grep --regex=ere --fuzzy-edits=1 'foo' "$FZ" >/dev/null 2>&1
assert_rc '--grep --regex=ere --fuzzy-edits rejected' 2 $?

# Case 87d — duplicate --fuzzy-edits flags rejected (matches the
# duplicate-flag refusal pattern from v1.1.3).
"$BIN" --grep --regex=fuzzy --fuzzy-edits=1 --fuzzy-edits=2 'foo' "$FZ" >/dev/null 2>&1
assert_rc 'duplicate --fuzzy-edits rejected' 2 $?

# Case 88 — --replace --regex=fuzzy --expect-1 (count-path through
# fuzzy iteration; needs exactly one fuzzy hit so unique-replace
# semantics are well-defined).
printf 'one\nzzz\n' > "$FZ"
"$BIN" --replace --regex=fuzzy 'one' 'TWO' --expect-1 "$FZ" >/dev/null 2>&1
assert_rc '--replace --regex=fuzzy --expect-1' 0 $?
RW_GOT=$(cat "$FZ")
case "$RW_GOT" in
    "TWO"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --replace --regex=fuzzy --expect-1 got: '$RW_GOT'" ;;
esac

# Case 89 — --grepfiles --regex=fuzzy across multiple files.
FZ2=/tmp/cyim-cli-smoke-fuzzy-b.txt
printf 'foo\nbar\n' > "$FZ"
printf 'fop\nbaz\n' > "$FZ2"
OUT=$("$BIN" --grepfiles --regex=fuzzy 'foo' "$FZ" "$FZ2" 2>&1)
assert_rc '--grepfiles --regex=fuzzy multi-file' 0 $?
case "$OUT" in
    *"$FZ:1:foo"*"$FZ2:1:fop"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grepfiles --regex=fuzzy output: '$OUT'" ;;
esac

# Case 90 — --regex=fuzzy compose with --context=N (still grep-side;
# proves fuzzy threads through the context-window pipeline).
printf 'aaa\nfoo\nbbb\n' > "$FZ"
OUT=$("$BIN" --grep --regex=fuzzy 'foo' --context=1 "$FZ" 2>&1)
assert_rc '--grep --regex=fuzzy --context=1' 0 $?
case "$OUT" in
    *"aaa"*"foo"*"bbb"*) PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --grep --regex=fuzzy --context output: '$OUT'" ;;
esac

rm -f "$FZ" "$FZ2"

rm -f "$REGEX_FIX" "$REGEX_FIX2" "$REGEX_REPLACE" "$REGEX_OLD" "$REGEX_NEW"

rm -f "$FIX" "$WRITE_FIX" "$BATCH_FIX"

# ── 1.8.3 audit F-1 — a short write must never be reported as success ──
#
# write(2) may transfer FEWER bytes than asked and return that count as a
# SUCCESS. Through 1.8.2 `buf_save_file` recorded the short count and
# returned it positive, so all three write verbs exited 0 with a truncated
# file on disk. Measured then: a 575-byte payload under a 100-byte
# RLIMIT_FSIZE exited 0 having destroyed 475 bytes.
#
# `ulimit -f` is in 512-byte blocks, so `ulimit -f 1` caps the file at 512.
# `trap '' XFSZ` matters: exceeding RLIMIT_FSIZE also raises SIGXFSZ, whose
# default action kills the process — an ignored disposition IS inherited
# across exec, so this lets cyim reach its own error path and be judged on
# its exit code rather than on a signal.
SHORTW=/tmp/cyim-cli-smoke-shortwrite.txt
PAYLOAD=/tmp/cyim-cli-smoke-payload.txt
: > "$PAYLOAD"
i=0
while [ $i -lt 60 ]; do printf '0123456789ABCDEF0123456789ABCDEF\n' >> "$PAYLOAD"; i=$((i + 1)); done   # ~2 KB

rm -f "$SHORTW"
( ulimit -f 1; trap '' XFSZ; "$BIN" --write "$SHORTW" < "$PAYLOAD" >/dev/null 2>&1 )
RC=$?
if [ "$RC" != "0" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --write under RLIMIT_FSIZE reported success (rc=0) on a truncated write"
fi

# The replacement GROWS each line, so the result is comfortably over the
# 512-byte cap. Shrinking it instead (e.g. -> "X") lands the whole output
# under the limit, the write succeeds, and the case proves nothing.
cp "$PAYLOAD" "$SHORTW"
( ulimit -f 1; trap '' XFSZ; "$BIN" --replace-all '0123456789ABCDEF0123456789ABCDEF' \
    '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF' "$SHORTW" >/dev/null 2>&1 )
RC=$?
if [ "$RC" != "0" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --replace-all under RLIMIT_FSIZE reported success (rc=0) on a truncated write"
fi

# Control: with no limit the same write succeeds and is byte-exact. Without
# this, the two cases above would also pass against a build that simply
# failed every save.
rm -f "$SHORTW"
"$BIN" --write "$SHORTW" < "$PAYLOAD" >/dev/null 2>&1
assert_rc '--write with no rlimit succeeds' 0 $?
if cmp -s "$PAYLOAD" "$SHORTW"; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: --write with no rlimit did not reproduce the payload byte-for-byte"
fi

# ── 1.8.4 / ADR 0006 — a failed write must not DESTROY the file ──────────
#
# 1.8.3 made the failure visible; 1.8.4 makes it harmless. The save now writes
# a sibling temp and renames it over the target, so a write that dies part way
# leaves the original bit-for-bit intact.
#
# This is the case that guards the subtle half of the change. An earlier draft
# of `buf_save_file` fell back to the in-place path on ANY atomic failure —
# which re-opens the target `O_TRUNC` and destroys exactly the content the
# atomic path had just preserved. Measured against that draft: 100 of 575
# bytes survived. Only a failed temp CREATE may fall back.
SAFE=/tmp/cyim-cli-smoke-atomic.txt
cp "$PAYLOAD" "$SAFE" 2>/dev/null || printf 'placeholder\n' > "$SAFE"
ORIG_SUM=$(cksum < "$SAFE")
( ulimit -f 1; trap '' XFSZ; "$BIN" --write "$SAFE" < "$PAYLOAD" >/dev/null 2>&1 )
RC=$?
NEW_SUM=$(cksum < "$SAFE")
if [ "$RC" != "0" ] && [ "$ORIG_SUM" = "$NEW_SUM" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: failed --write did not leave the original intact (rc=$RC)"
fi

# No temp may survive a failed save.
LEFTOVER=$(ls /tmp/cyim-cli-smoke-atomic.txt.cyimtmp.* 2>/dev/null | wc -l)
if [ "$LEFTOVER" = "0" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: a .cyimtmp. temp survived a failed save"
    rm -f /tmp/cyim-cli-smoke-atomic.txt.cyimtmp.*
fi

# ── ADR 0006 in-place conditions, from the outside ───────────────────────
# Each of these is a file shape where renaming would break something the user
# relies on. The assertion is that the shape SURVIVES the save.

# (1) A symlink must still be a symlink, and its target must get the bytes.
SL_REAL=/tmp/cyim-cli-smoke-real.txt
SL_LINK=/tmp/cyim-cli-smoke-link.txt
printf 'before\n' > "$SL_REAL"
rm -f "$SL_LINK"
ln -s "$SL_REAL" "$SL_LINK"
printf 'after\n' | "$BIN" --write "$SL_LINK" >/dev/null 2>&1
if [ -L "$SL_LINK" ] && [ "$(cat "$SL_REAL")" = "after" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: saving through a symlink replaced the link or missed the target"
fi
rm -f "$SL_REAL" "$SL_LINK"

# (2) A hardlink set must stay linked — the other name sees the new content.
HL_A=/tmp/cyim-cli-smoke-hard-a.txt
HL_B=/tmp/cyim-cli-smoke-hard-b.txt
printf 'before\n' > "$HL_A"
rm -f "$HL_B"
ln "$HL_A" "$HL_B"
printf 'after\n' | "$BIN" --write "$HL_A" >/dev/null 2>&1
if [ "$(cat "$HL_B")" = "after" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: saving a hardlinked file broke the link (other name kept old content)"
fi
rm -f "$HL_A" "$HL_B"

# (3) Permission bits must survive the atomic path — a mode-600 file coming
# back as 644 is a security regression, not a cosmetic one.
MODE_F=/tmp/cyim-cli-smoke-mode.txt
printf 'before\n' > "$MODE_F"
chmod 600 "$MODE_F"
printf 'after\n' | "$BIN" --write "$MODE_F" >/dev/null 2>&1
MODE_AFTER=$(ls -l "$MODE_F" | cut -c1-10)
if [ "$MODE_AFTER" = "-rw-------" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: mode not preserved across save — got '$MODE_AFTER', expected '-rw-------'"
fi
rm -f "$MODE_F"

# (4) A writable file in a NON-writable directory must still save, via the
# in-place fallback — the temp cannot be created beside it.
RO_DIR=/tmp/cyim-cli-smoke-rodir
rm -rf "$RO_DIR"; mkdir -p "$RO_DIR"
RO_F="$RO_DIR/f.txt"
printf 'before\n' > "$RO_F"
chmod 0555 "$RO_DIR"
printf 'after\n' | "$BIN" --write "$RO_F" >/dev/null 2>&1
RO_RC=$?
chmod 0755 "$RO_DIR"
if [ "$RO_RC" = "0" ] && [ "$(cat "$RO_F")" = "after" ]; then
    PASS=$((PASS + 1))
else
    FAIL=$((FAIL + 1))
    echo "FAIL: writable file in a read-only directory did not save (rc=$RO_RC)"
fi
rm -rf "$RO_DIR"

rm -f "$SHORTW" "$PAYLOAD" "$SAFE"

# ── 1.12.0: failure messages say which pair and how many ─────────────
# Filed by agnos (docs/development/issues/archive/2026-08-29-batch-and-
# expect-diagnostics.md). The exit codes are the contract and do not change; the
# stderr text gains what the caller needs to act on it.
assert_err_has() {
    case "$3" in
        *"$2"*) PASS=$((PASS + 1)) ;;
        *) FAIL=$((FAIL + 1)); echo "FAIL: $1 — stderr lacks '$2': $3" ;;
    esac
}
assert_err_lacks() {
    case "$3" in
        *"$2"*) FAIL=$((FAIL + 1)); echo "FAIL: $1 — stderr has '$2': $3" ;;
        *) PASS=$((PASS + 1)) ;;
    esac
}
DIAG=/tmp/cyim-cli-smoke-diag.txt

printf 'a\nb\nc\n' > "$DIAG"
err=$(printf 'a\0A\0b\0B\0NOPE\0Z\0' | "$BIN" --batch "$DIAG" 2>&1 >/dev/null); rc=$?
assert_rc '--batch: missing pair 3 still exits 4' 4 $rc
assert_err_has '--batch names the missing pair' 'pair 3/3' "$err"
assert_err_has '--batch quotes the missing OLD' '"NOPE"' "$err"

printf 'x x x\nunique\n' > "$DIAG"
err=$(printf 'unique\0U\0x\0X\0' | "$BIN" --batch "$DIAG" 2>&1 >/dev/null); rc=$?
assert_rc '--batch: non-unique pair 2 still exits 5' 5 $rc
assert_err_has '--batch names the non-unique pair' 'pair 2/2' "$err"
assert_err_has '--batch says how many times' '3 times' "$err"

printf 'one tok\n' > "$DIAG"
err=$("$BIN" --replace tok TOK --expect-N=3 "$DIAG" 2>&1 >/dev/null); rc=$?
assert_rc '--expect-N mismatch still exits 6' 6 $rc
assert_err_has '--expect-N reports both counts' 'expected 3, found 1' "$err"

printf 'dup dup\n' > "$DIAG"
err=$("$BIN" --replace dup D "$DIAG" 2>&1 >/dev/null); rc=$?
assert_rc '--replace non-unique still exits 5' 5 $rc
assert_err_has '--replace says how many times' '2 times' "$err"

printf 'value = NEWVAL\n' > "$DIAG"
err=$("$BIN" --replace OLDVAL NEWVAL "$DIAG" 2>&1 >/dev/null); rc=$?
assert_rc '--replace already applied still exits 4' 4 $rc
assert_err_has '--replace hints the edit is already applied' 'already applied?' "$err"
err=$("$BIN" --replace OLDVAL ABSENT "$DIAG" 2>&1 >/dev/null)
assert_err_lacks '--replace: no hint when NEW is absent' 'already applied' "$err"

printf 'N and N\n' > "$DIAG"
err=$("$BIN" --replace OLDVAL N "$DIAG" 2>&1 >/dev/null)
assert_err_lacks '--replace: no hint when NEW is not unique' 'already applied' "$err"
err=$("$BIN" --replace-all OLDVAL N "$DIAG" 2>&1 >/dev/null)
assert_err_has '--replace-all: hint when NEW is present' 'already applied?' "$err"

printf 'A\nb\n' > "$DIAG"
err=$(printf 'a\0A\0' | "$BIN" --batch "$DIAG" 2>&1 >/dev/null); rc=$?
assert_rc '--batch already applied still exits 4' 4 $rc
assert_err_has '--batch hints the pair is already applied' 'already applied?' "$err"
if [ "$(cat "$DIAG")" = "$(printf 'A\nb')" ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: --batch modified the file on exit 4"; fi

# The OLD excerpt is the caller's own text, but it reaches a terminal: only
# its first line, at most 60 bytes, with control bytes neutralized.
printf 'q\n' > "$DIAG"
err=$(printf 'ZZ\033[31m0123456789012345678901234567890123456789012345678901234567890123456789\nsecond\0X\0' \
    | "$BIN" --batch "$DIAG" 2>&1 >/dev/null)
assert_err_has '--batch excerpt neutralizes ESC' 'ZZ?[31m' "$err"
assert_err_has '--batch excerpt marks the cut' '..."' "$err"
assert_err_lacks '--batch excerpt stops at the first line' 'second' "$err"
assert_err_lacks '--batch excerpt carries no raw ESC' "$(printf '\033')" "$err"
# 'a' then 2-byte characters: byte 60 falls inside one. Cutting there would
# leave half a character, which the sanitizer shows as '?'.
err=$( { printf 'a'; i=0; while [ $i -lt 40 ]; do printf '\303\251'; i=$((i + 1)); done; printf '\0X\0'; } \
    | "$BIN" --batch "$DIAG" 2>&1 >/dev/null)
assert_err_lacks '--batch excerpt never splits a UTF-8 character' '?..."' "$err"
assert_err_has '--batch excerpt keeps whole characters' "$(printf '\303\251...')" "$err"
rm -f "$DIAG"

# ── 1.12.1: --expect / --expect-not on the replace verbs ─────────────
# Proposal § 3 (docs/development/proposals/2026-08-29-line-anchored-and-
# cyrius-aware-edits.md). The same post-save assertion --write and --batch
# have: checked on the saved result, exit 6, the file stays saved. It shares
# no slot with --expect-N, which counts OLD before the substitution.
EXP=/tmp/cyim-cli-smoke-expect.txt
assert_file() {
    if [ "$(cat "$2")" = "$3" ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: $1 — file is: $(cat "$2")"; fi
}

printf 'alpha beta\n' > "$EXP"
"$BIN" --replace beta BETA "$EXP" --expect=BETA >/dev/null 2>&1
assert_rc '--replace --expect=PAT (holds)' 0 $?
assert_file '--replace --expect=PAT saved' "$EXP" 'alpha BETA'

printf 'alpha beta\n' > "$EXP"
err=$("$BIN" --replace beta BETA "$EXP" --expect=GAMMA 2>&1 >/dev/null); rc=$?
assert_rc '--replace --expect=PAT (miss)' 6 $rc
assert_err_has '--replace --expect miss names the assertion' '--expect pattern not found in result' "$err"
assert_file '--replace --expect is checked AFTER the save' "$EXP" 'alpha BETA'

printf 'alpha beta\n' > "$EXP"
"$BIN" --replace beta BETA --expect-not=beta "$EXP" >/dev/null 2>&1
assert_rc '--replace --expect-not=PAT (holds)' 0 $?

printf 'alpha beta\n' > "$EXP"
err=$("$BIN" --replace beta BETA "$EXP" --expect-not=BETA 2>&1 >/dev/null); rc=$?
assert_rc '--replace --expect-not=PAT (present)' 6 $rc
assert_err_has '--replace --expect-not names the assertion' '--expect-not pattern present in result' "$err"

printf 'a a a\n' > "$EXP"
"$BIN" --replace-all a b --expect-not=a "$EXP" >/dev/null 2>&1
assert_rc '--replace-all --expect-not=PAT (all gone)' 0 $?

printf 'alpha beta\n' > "$EXP"
"$BIN" --replace --expect=BETA beta BETA "$EXP" >/dev/null 2>&1
assert_rc '--replace --expect=PAT before the positionals' 0 $?

printf 'alpha beta\n' > "$EXP"
"$BIN" --replace beta BETA "$EXP" --expect-1 --expect=BETA >/dev/null 2>&1
assert_rc '--replace --expect-1 and --expect together' 0 $?

printf 'alpha beta\n' > "$EXP"
"$BIN" --replace beta BETA "$EXP" --expect=BETA --expect-not=beta >/dev/null 2>&1
assert_rc '--replace --expect + --expect-not (one slot: duplicate)' 2 $?
assert_file '--replace refused before writing' "$EXP" 'alpha beta'

"$BIN" --replace beta BETA "$EXP" --expect= >/dev/null 2>&1
assert_rc '--replace --expect= (empty pattern)' 2 $?

printf 'no match here\n' > "$EXP"
"$BIN" --replace-all OLDVAL X "$EXP" --expect-N=0 --expect=match >/dev/null 2>&1
assert_rc '--expect-N=0 no-op + --expect on the unchanged file (holds)' 0 $?
"$BIN" --replace-all OLDVAL X "$EXP" --expect-N=0 --expect=absent >/dev/null 2>&1
assert_rc '--expect-N=0 no-op + --expect on the unchanged file (miss)' 6 $?

printf 'alpha beta\n' > "$EXP"
out=$("$BIN" --replace beta BETA "$EXP" --wc --expect=GAMMA 2>/dev/null)
assert_err_lacks '--replace --wc prints nothing when --expect fails' "$EXP" "$out"

printf 'foo boo\n' > "$EXP"
"$BIN" --replace-all --regex=ere 'o+' 0 "$EXP" --expect='f0 b0' >/dev/null 2>&1
assert_rc '--replace-all --regex with a literal --expect' 0 $?

EXP_OLD=/tmp/cyim-cli-smoke-expect.old
EXP_NEW=/tmp/cyim-cli-smoke-expect.new
printf 'beta' > "$EXP_OLD"
printf 'BETA' > "$EXP_NEW"
printf 'alpha beta\n' > "$EXP"
"$BIN" --replace-files "$EXP_OLD" "$EXP_NEW" "$EXP" --expect=BETA >/dev/null 2>&1
assert_rc '--replace-files --expect=PAT (holds)' 0 $?
printf 'beta beta\n' > "$EXP"
"$BIN" --replace-files-all "$EXP_OLD" "$EXP_NEW" "$EXP" --expect-not=BETA >/dev/null 2>&1
assert_rc '--replace-files-all --expect-not=PAT (present)' 6 $?
rm -f "$EXP" "$EXP_OLD" "$EXP_NEW"

# ── 1.12.2: --dry-run ─────────────────────────────────────────────────
# Proposal § 2. Prints a unified diff of what the edit would do and writes
# nothing: exit 0 when it would change the file, 1 when it would not (the
# --grep convention for "nothing to show"). Every other check runs as usual,
# so a dry run that would fail fails the same way.
DRY=/tmp/cyim-cli-smoke-dry.txt
printf 'alpha beta\ngamma\n' > "$DRY"
out=$("$BIN" --replace beta BETA "$DRY" --dry-run 2>/dev/null); rc=$?
assert_rc '--replace --dry-run (would change)' 0 $rc
assert_err_has '--dry-run prints the old line' '-alpha beta' "$out"
assert_err_has '--dry-run prints the new line' '+alpha BETA' "$out"
assert_err_has '--dry-run names the file' "--- $DRY" "$out"
assert_file '--dry-run writes nothing' "$DRY" "$(printf 'alpha beta\ngamma')"

out=$("$BIN" --replace beta beta "$DRY" --dry-run 2>/dev/null); rc=$?
assert_rc '--replace --dry-run (would change nothing)' 1 $rc
if [ -z "$out" ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: no-op dry run printed: $out"; fi

"$BIN" --replace absent X "$DRY" --dry-run >/dev/null 2>&1
assert_rc '--replace --dry-run: OLD missing still exits 4' 4 $?
printf 'dup dup\n' > "$DRY"
"$BIN" --replace dup D "$DRY" --dry-run >/dev/null 2>&1
assert_rc '--replace --dry-run: OLD not unique still exits 5' 5 $?
"$BIN" --replace-all dup D "$DRY" --dry-run --expect-N=3 >/dev/null 2>&1
assert_rc '--replace-all --dry-run: --expect-N mismatch still exits 6' 6 $?

printf 'alpha beta\ngamma\n' > "$DRY"
out=$("$BIN" --replace beta BETA "$DRY" --dry-run --expect=MISSING 2>/dev/null); rc=$?
assert_rc '--dry-run --expect miss: exit 6' 6 $rc
assert_err_has '--dry-run --expect miss still shows the diff' '+alpha BETA' "$out"
assert_file '--dry-run --expect miss writes nothing' "$DRY" "$(printf 'alpha beta\ngamma')"

"$BIN" --replace beta BETA "$DRY" --dry-run --wc >/dev/null 2>&1
assert_rc '--dry-run with --wc refused' 2 $?
"$BIN" --replace beta BETA "$DRY" --dry-run --dry-run >/dev/null 2>&1
assert_rc '--dry-run twice refused' 2 $?

printf 'a1\na2\nb\n' > "$DRY"
out=$(printf 'a1\0A1\0b\0B\0' | "$BIN" --batch "$DRY" --dry-run 2>/dev/null); rc=$?
assert_rc '--batch --dry-run' 0 $rc
assert_err_has '--batch --dry-run shows the first pair' '+A1' "$out"
assert_err_has '--batch --dry-run shows the second pair' '+B' "$out"
assert_file '--batch --dry-run writes nothing' "$DRY" "$(printf 'a1\na2\nb')"

out=$(printf 'new text\n' | "$BIN" --write "$DRY" --dry-run 2>/dev/null); rc=$?
assert_rc '--write --dry-run' 0 $rc
assert_err_has '--write --dry-run shows the new content' '+new text' "$out"
assert_file '--write --dry-run writes nothing' "$DRY" "$(printf 'a1\na2\nb')"
printf 'a1\na2\nb\n' | "$BIN" --write "$DRY" --dry-run >/dev/null 2>&1
assert_rc '--write --dry-run, same content' 1 $?

DRY_NEW=/tmp/cyim-cli-smoke-dry-new.txt
rm -f "$DRY_NEW"
out=$(printf 'fresh\n' | "$BIN" --write "$DRY_NEW" --dry-run 2>/dev/null); rc=$?
assert_rc '--write --dry-run to a new file' 0 $rc
assert_err_has '--write --dry-run to a new file diffs from empty' '@@ -0,0 +1 @@' "$out"
if [ ! -e "$DRY_NEW" ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: --write --dry-run created $DRY_NEW"; fi

DRY_OLD=/tmp/cyim-cli-smoke-dry.old
DRY_NEWF=/tmp/cyim-cli-smoke-dry.new
printf 'gamma' > "$DRY_OLD"
printf 'GAMMA' > "$DRY_NEWF"
printf 'alpha\ngamma\n' > "$DRY"
"$BIN" --replace-files "$DRY_OLD" "$DRY_NEWF" "$DRY" --dry-run >/dev/null 2>&1
assert_rc '--replace-files --dry-run' 0 $?

printf 'foo boo\n' > "$DRY"
"$BIN" --replace-all --regex=ere 'o+' 0 "$DRY" --dry-run >/dev/null 2>&1
assert_rc '--replace-all --regex --dry-run' 0 $?

# The diff applies: patching a copy gives what the real edit writes.
if command -v patch >/dev/null 2>&1; then
    i=1; : > "$DRY"
    while [ $i -le 40 ]; do printf 'line %s\n' "$i" >> "$DRY"; i=$((i + 1)); done
    printf 'tail without newline' >> "$DRY"
    cp "$DRY" "$DRY.copy"
    "$BIN" --replace-all 'line 1' 'LINE 1' "$DRY" --dry-run > "$DRY.diff" 2>/dev/null
    patch -s "$DRY.copy" < "$DRY.diff" >/dev/null 2>&1
    PRC=$?
    "$BIN" --replace-all 'line 1' 'LINE 1' "$DRY" >/dev/null 2>&1
    if [ "$PRC" = "0" ] && cmp -s "$DRY" "$DRY.copy"; then
        PASS=$((PASS + 1))
    else
        FAIL=$((FAIL + 1)); echo "FAIL: patch(1) did not turn the dry-run diff into the real edit (patch rc=$PRC)"
    fi
    rm -f "$DRY.copy" "$DRY.diff"
fi
rm -f "$DRY" "$DRY_NEW" "$DRY_OLD" "$DRY_NEWF"

# ── 1.12.3: --replace-lines / --batch-lines ───────────────────────────
# Proposal § 1: line-addressed edits that pair with a line-addressed read.
# --expect-first is mandatory and must equal line A exactly, so an earlier
# edit that shifted the file cannot send the replacement to the wrong lines.
RL=/tmp/cyim-cli-smoke-lines.txt
RLN=/tmp/cyim-cli-smoke-lines.new
fresh5() { printf 'l1\nl2\nl3\nl4\nl5\n' > "$RL"; }

fresh5
printf 'X\nY\n' | "$BIN" --replace-lines 2:3 - "$RL" --expect-first=l2 >/dev/null 2>&1
assert_rc '--replace-lines A:B - FILE (stdin NEW)' 0 $?
assert_file '--replace-lines replaces lines 2-3' "$RL" "$(printf 'l1\nX\nY\nl4\nl5')"

fresh5
printf 'Z' > "$RLN"
"$BIN" --replace-lines --expect-first=l2 2:2 "$RLN" "$RL" >/dev/null 2>&1
assert_rc '--replace-lines with a NEWFILE, flag first' 0 $?
assert_file '--replace-lines adds the missing newline so l3 stays its own line' "$RL" "$(printf 'l1\nZ\nl3\nl4\nl5')"

fresh5
err=$(printf 'X\n' | "$BIN" --replace-lines 2:2 - "$RL" --expect-first=WRONG 2>&1 >/dev/null); rc=$?
assert_rc '--replace-lines --expect-first mismatch' 6 $rc
assert_err_has '--expect-first mismatch quotes line A' '"l2"' "$err"
assert_file '--expect-first mismatch writes nothing' "$RL" "$(printf 'l1\nl2\nl3\nl4\nl5')"

printf 'X\n' | "$BIN" --replace-lines 2:2 - "$RL" >/dev/null 2>&1
assert_rc '--replace-lines without --expect-first' 2 $?
printf 'X\n' | "$BIN" --replace-lines 2:2 - "$RL" --expect-first=l2 --expect-first=l2 >/dev/null 2>&1
assert_rc '--replace-lines --expect-first twice' 2 $?

err=$(printf 'X\n' | "$BIN" --replace-lines 5:9 - "$RL" --expect-first=l5 2>&1 >/dev/null); rc=$?
assert_rc '--replace-lines past the end' 4 $rc
assert_err_has '--replace-lines past the end says how many lines' '5 lines' "$err"
for bad in 3-4 0:2 4:3 a:b 2: :3; do
    printf 'X\n' | "$BIN" --replace-lines "$bad" - "$RL" --expect-first=l2 >/dev/null 2>&1
    assert_rc "--replace-lines malformed range '$bad'" 2 $?
done

fresh5
printf '' | "$BIN" --replace-lines 2:4 - "$RL" --expect-first=l2 >/dev/null 2>&1
assert_rc '--replace-lines with empty NEW deletes' 0 $?
assert_file '--replace-lines 2:4 deleted' "$RL" "$(printf 'l1\nl5')"

printf 'a\nb' > "$RL"
printf 'c' | "$BIN" --replace-lines 2:2 - "$RL" --expect-first=b >/dev/null 2>&1
assert_rc '--replace-lines through a last line with no newline' 0 $?
if [ "$(od -An -c "$RL" | tr -d ' \n')" = 'a\nc' ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: no-newline last line: $(od -c "$RL")"; fi

printf 'a\n\nb\n' > "$RL"
printf 'X\n' | "$BIN" --replace-lines 2:2 - "$RL" --expect-first= >/dev/null 2>&1
assert_rc '--expect-first= matches an empty line' 0 $?
assert_file '--expect-first= replaced the empty line' "$RL" "$(printf 'a\nX\nb')"

fresh5
out=$(printf 'X\n' | "$BIN" --replace-lines 3:3 - "$RL" --expect-first=l3 --dry-run 2>/dev/null); rc=$?
assert_rc '--replace-lines --dry-run' 0 $rc
assert_err_has '--replace-lines --dry-run shows the change' '+X' "$out"
assert_file '--replace-lines --dry-run writes nothing' "$RL" "$(printf 'l1\nl2\nl3\nl4\nl5')"
printf 'X\n' | "$BIN" --replace-lines 3:3 - "$RL" --expect-first=l3 --expect=MISSING >/dev/null 2>&1
assert_rc '--replace-lines --expect miss' 6 $?
fresh5
out=$(printf 'X\n' | "$BIN" --replace-lines 3:3 - "$RL" --expect-first=l3 --wc=l 2>/dev/null)
assert_err_has '--replace-lines --wc=l' "5 $RL" "$out"
"$BIN" --replace-lines 3:3 /nonexistent/new.txt "$RL" --expect-first=X >/dev/null 2>&1
assert_rc '--replace-lines NEWFILE missing' 3 $?

# --batch-lines: triples A:B\0FIRST\0NEW\0, every range resolved against the
# ORIGINAL file, so the order they arrive in does not matter.
fresh10() { : > "$RL"; i=1; while [ $i -le 10 ]; do printf 'l%s\n' $i >> "$RL"; i=$((i + 1)); done; }
fresh10
{ printf '7:7\0l7\0C\n\0'; printf '2:3\0l2\0A\nB\n\0'; } | "$BIN" --batch-lines "$RL" >/dev/null 2>&1
assert_rc '--batch-lines (two triples, out of order)' 0 $?
assert_file '--batch-lines applied both against the original' "$RL" "$(printf 'l1\nA\nB\nl4\nl5\nl6\nC\nl8\nl9\nl10')"

printf 'dup\ndup\ndup\ndup\ndup\ndup\n' > "$RL"
{ printf '2:2\0dup\0X\n\0'; printf '5:5\0dup\0Y\n\0'; } | "$BIN" --batch-lines "$RL" >/dev/null 2>&1
assert_rc '--batch-lines on identical lines --replace cannot tell apart' 0 $?
assert_file '--batch-lines hit exactly lines 2 and 5' "$RL" "$(printf 'dup\nX\ndup\ndup\nY\ndup')"

fresh10
err=$({ printf '2:4\0l2\0A\n\0'; printf '4:5\0l4\0B\n\0'; } | "$BIN" --batch-lines "$RL" 2>&1 >/dev/null); rc=$?
assert_rc '--batch-lines overlapping ranges' 2 $rc
assert_err_has '--batch-lines names the overlap' 'overlap' "$err"
err=$({ printf '2:2\0l2\0A\n\0'; printf '4:4\0WRONG\0B\n\0'; } | "$BIN" --batch-lines "$RL" 2>&1 >/dev/null); rc=$?
assert_rc '--batch-lines --expect-first mismatch in triple 2' 6 $rc
assert_err_has '--batch-lines names the triple' 'triple 2/2' "$err"
assert_file '--batch-lines failure writes nothing' "$RL" "$(printf 'l1\nl2\nl3\nl4\nl5\nl6\nl7\nl8\nl9\nl10')"
printf '9:12\0l9\0A\n\0' | "$BIN" --batch-lines "$RL" >/dev/null 2>&1
assert_rc '--batch-lines past the end' 4 $?
printf '2:2\0l2\0' | "$BIN" --batch-lines "$RL" >/dev/null 2>&1
assert_rc '--batch-lines incomplete triple' 2 $?
printf '2:2\0l2\0A' | "$BIN" --batch-lines "$RL" >/dev/null 2>&1
assert_rc '--batch-lines missing trailing NUL' 2 $?
out=$(printf '2:2\0l2\0A\n\0' | "$BIN" --batch-lines "$RL" --dry-run 2>/dev/null); rc=$?
assert_rc '--batch-lines --dry-run' 0 $rc
assert_err_has '--batch-lines --dry-run shows the change' '+A' "$out"
assert_file '--batch-lines --dry-run writes nothing' "$RL" "$(printf 'l1\nl2\nl3\nl4\nl5\nl6\nl7\nl8\nl9\nl10')"
rm -f "$RL" "$RLN"

# ── 1.12.3 closeout review: load errors, --write --dry-run targets, paths ──
REV=/tmp/cyim-cli-smoke-review
rm -rf "$REV"; mkdir -p "$REV/sub"
printf 'a\nb\nc\n' > "$REV/f"
printf 'X\n' > "$REV/old"
"$BIN" --replace-lines 1:2 "$REV/sub" "$REV/f" --expect-first=a >/dev/null 2>&1
assert_rc '--replace-lines with a directory as NEWFILE (1.12.2: 0, lines deleted)' 3 $?
assert_file '--replace-lines with a directory as NEWFILE writes nothing' "$REV/f" "$(printf 'a\nb\nc')"
printf 'b' > "$REV/old"
"$BIN" --replace-files "$REV/old" "$REV/sub" "$REV/f" >/dev/null 2>&1
assert_rc '--replace-files with a directory as NEW_FILE (1.12.2: 0, b deleted)' 3 $?
assert_file '--replace-files with a directory as NEW_FILE writes nothing' "$REV/f" "$(printf 'a\nb\nc')"
"$BIN" --replace a A "$REV/sub" >/dev/null 2>&1
assert_rc '--replace on a directory' 3 $?

: | "$BIN" --write --dry-run "$REV/new-empty" >/dev/null 2>&1
assert_rc '--write --dry-run, new file, empty stdin: still a change (1.12.2: 1)' 0 $?
if [ ! -e "$REV/new-empty" ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: --write --dry-run created a file"; fi
printf 'x\n' | "$BIN" --write --dry-run "$REV/sub" >/dev/null 2>&1
assert_rc '--write --dry-run on a directory (1.12.2: 0)' 3 $?
if [ "$(id -u)" != "0" ]; then
    printf 'old\n' > "$REV/unreadable"; chmod 200 "$REV/unreadable"
    printf 'new\n' | "$BIN" --write --dry-run "$REV/unreadable" >/dev/null 2>&1
    assert_rc '--write --dry-run on an unreadable file (1.12.2: 0, diffed from empty)' 3 $?
    chmod 600 "$REV/unreadable"
fi

# A path with a space: the header ends it with a tab, as GNU diff does, so
# patch -p0 finds the file.
if command -v patch >/dev/null 2>&1; then
    printf 'one\ntwo\n' > "$REV/my file.txt"
    ( cd "$REV" && "$BIN" --replace two TWO 'my file.txt' --dry-run > sp.diff 2>/dev/null && patch -s -p0 < sp.diff >/dev/null 2>&1 )
    assert_file 'patch -p0 applies a dry-run diff for a path with a space' "$REV/my file.txt" "$(printf 'one\nTWO')"
fi
rm -rf "$REV"

# ── 1.13.0: a failed write to stdout is exit 7 ──────────────────────────
# Through 1.12.3 stdout writes were unchecked: `--grep x f > /dev/full` exited
# 0, "matches printed", having printed nothing. Exit 7 replaces a success the
# output did not deliver; a verb's own failure code still wins.
OUTF=/tmp/cyim-cli-smoke-out.txt
printf 'alpha\nbeta\n' > "$OUTF"
err=$("$BIN" --grep alpha "$OUTF" 2>&1 >/dev/full); rc=$?
assert_rc '--grep to a full device' 7 $rc
assert_err_has '--grep names the stdout failure' 'could not write to stdout' "$err"
"$BIN" --grep alpha "$OUTF" >&- 2>/dev/null
assert_rc '--grep with stdout closed' 7 $?
"$BIN" --grep NOPE "$OUTF" >/dev/full 2>/dev/null
assert_rc '--grep with no match prints nothing: still 1' 1 $?
"$BIN" --grepfiles alpha "$OUTF" "$OUTF" >/dev/full 2>/dev/null
assert_rc '--grepfiles to a full device' 7 $?
"$BIN" --grep --context=1 alpha "$OUTF" >/dev/full 2>/dev/null
assert_rc '--grep --context to a full device' 7 $?

printf 'x\n' | "$BIN" --write "$OUTF" --wc >/dev/full 2>/dev/null
assert_rc '--write --wc to a full device: saved, report lost' 7 $?
assert_file '--write --wc to a full device still saved' "$OUTF" 'x'
printf 'x\n' | "$BIN" --write "$OUTF" >/dev/full 2>/dev/null
assert_rc '--write without --wc prints nothing: still 0' 0 $?

printf 'alpha\n' > "$OUTF"
"$BIN" --replace alpha ALPHA "$OUTF" --dry-run >/dev/full 2>/dev/null
assert_rc '--dry-run to a full device' 7 $?
assert_file '--dry-run to a full device writes nothing' "$OUTF" 'alpha'
"$BIN" --replace alpha ALPHA "$OUTF" --dry-run --expect=MISSING >/dev/full 2>/dev/null
assert_rc '--dry-run --expect miss to a full device: 6 wins' 6 $?

"$BIN" --help >/dev/full 2>/dev/null
assert_rc '--help to a full device' 7 $?
"$BIN" --version >/dev/full 2>/dev/null
assert_rc '--version to a full device' 7 $?
"$BIN" --help >/dev/null 2>&1
assert_rc '--help normally' 0 $?
out=$("$BIN" --grep alpha "$OUTF" 2>/dev/null); rc=$?
assert_rc '--grep normally' 0 $rc
assert_err_has '--grep normally prints FILE:N:LINE' "$OUTF:1:alpha" "$out"
rm -f "$OUTF"

# ── 1.14.0: GNU BRE, backreferences, and a search that gives up ─────────
# bre is GNU's since the cyrius 6.7.24 pin, so GNU grep is the judge: the same
# lines, for each construct that is new. Through 1.13.2 `\+`, `\?` and `\|`
# were literal text there, and a backreference was refused.
RXF=/tmp/cyim-cli-smoke-rx.txt
printf 'abab x\nabac\na|b\na+b aab\nfoo bar\nfoobar\ncolor colour\nthe the end\n\n' > "$RXF"
for p in '\(ab\)\1' 'a\|x' 'a\+b' 'colou\?r' '\bbar' '\w\w\w ' '\<\(\w\+\) \1\>' 'a|b' 'a+b'; do
    want=$(grep -n -- "$p" "$RXF")
    got=$("$BIN" --grep --regex=bre "$p" "$RXF" 2>&1 | sed 's/^[^:]*://')
    if [ -n "$want" ] && [ "$got" = "$want" ]; then
        PASS=$((PASS + 1))
    else
        FAIL=$((FAIL + 1)); echo "FAIL: --regex=bre '$p': got '$got', GNU grep says '$want'"
    fi
done

# The longest match from the leftmost start, which a replacement shows, and a
# `*` with nothing in front of it, which is a plain one. GNU sed is the judge.
for p in 'xa*\(ab\)*' '\(ab\|abab\)$' '^*'; do
    printf 'xaaab abab\n' > "$RXF"
    [ "$p" = '^*' ] && printf '*x\n' > "$RXF"
    want=$(sed "s/$p/-/" "$RXF")
    "$BIN" --replace --regex=bre "$p" - "$RXF" >/dev/null 2>&1
    assert_rc "--replace --regex=bre '$p'" 0 $?
    assert_file "--regex=bre '$p' replaces what GNU sed does" "$RXF" "$want"
done
printf 'abab x\nabac\n' > "$RXF"

# Which flavors take a backreference, as --help says it.
OUT=$("$BIN" --grep --regex=pcre '(ab)\1' "$RXF" 2>&1)
assert_rc '--regex=pcre takes a backreference' 0 $?
assert_err_has '--regex=pcre matches a backreference' "$RXF:1:abab x" "$OUT"
"$BIN" --grep --regex=re2 '(ab)\1' "$RXF" >/dev/null 2>&1
assert_rc '--regex=re2 refuses a backreference' 2 $?
"$BIN" --grep --regex=vim '\(ab\)\1' "$RXF" >/dev/null 2>&1
assert_rc '--regex=vim refuses a backreference' 2 $?
printf 'abab\nab1\n' > "$RXF"
OUT=$("$BIN" --grep --regex=ere '(ab)\1' "$RXF" 2>&1)
assert_rc '--regex=ere reads \1 as the digit 1' 0 $?
case "$OUT" in
    "$RXF:2:ab1") PASS=$((PASS + 1)) ;;
    *) FAIL=$((FAIL + 1)); echo "FAIL: --regex=ere '(ab)\\1' output: '$OUT'" ;;
esac
# NEW is literal text: no group references in it.
"$BIN" --replace --regex=pcre '(ab)\1' '<\1>' "$RXF" >/dev/null 2>&1
assert_rc '--replace --regex=pcre with a \1 in NEW' 0 $?
assert_file 'a \1 in NEW is literal text' "$RXF" "$(printf '<\\1>\nab1')"

# A search that gives up is an error, not "no match". Line 2 is the classic
# exponential case; line 1 and line 3 match.
LONG=$(printf 'a%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30)
printf 'aaaa!\n%s%s\naaaa!\n' "$LONG" "$LONG" > "$RXF"
GAVE="$(cat "$RXF")"
for v in --replace --replace-all; do
    err=$("$BIN" $v --regex=pcre '(a+)+!' X "$RXF" 2>&1 >/dev/null); rc=$?
    assert_rc "$v --regex=pcre gives up (1.13.2: replaced line 1 only, 0)" 2 $rc
    assert_err_has "$v says that it gave up" 'gave up' "$err"
    assert_file "$v that gave up leaves FILE alone" "$RXF" "$GAVE"
done
"$BIN" --replace-all --regex=pcre '(a+)+!' X --expect-N=1 "$RXF" >/dev/null 2>&1
assert_rc '--replace-all that gave up, over an --expect-N that would have held' 2 $?
out=$("$BIN" --grep --regex=pcre '(a+)+!' "$RXF" 2>/dev/null); rc=$?
assert_rc '--grep --regex=pcre gives up on a line (1.13.2: 0, line skipped)' 2 $rc
assert_err_has '--grep prints what it found before that' "$RXF:1:aaaa!" "$out"
err=$("$BIN" --grep --regex=pcre '(a+)+!' "$RXF" 2>&1 >/dev/null)
assert_err_has '--grep names the line' "at line 2 of $RXF" "$err"
printf '%s%s\n' "$LONG" "$LONG" > "$RXF.2"
err=$("$BIN" --grepfiles --regex=pcre '(a+)+!' "$RXF.2" "$RXF" 2>&1 >/dev/null); rc=$?
assert_rc '--grepfiles --regex=pcre gives up on a line (1.13.2: 0)' 2 $rc
assert_err_has '--grepfiles names the file' "at line 1 of $RXF.2" "$err"
"$BIN" --grep --regex=bre '\(a*\)*\(a*\)*\1\2b' "$RXF.2" >/dev/null 2>&1
assert_rc '--grep --regex=bre with a backreference gives up' 2 $?
"$BIN" --grep --regex=pcre 'b' "$RXF.2" >/dev/null 2>&1
assert_rc '--grep --regex=pcre that finds nothing is still 1' 1 $?

# The step limit grows with the text, so a match far into a big file is found
# (1.13.2: "OLD not found", past about the 300th kilobyte).
awk 'BEGIN { for (i = 0; i < 40000; i++) print "filler line number " i; print "the NEEDLE42 is here" }' > "$RXF"
for r in 'pcre NEEDLE\d+' 'pcre (foo|NEED)LE\w+' 'bre \([A-Z]\)\1DLE42'; do
    "$BIN" --replace --dry-run --regex="${r%% *}" "${r#* }" X "$RXF" >/dev/null 2>&1
    assert_rc "--replace --regex=$r in the last line of a megabyte" 0 $?
done
# Out of room to backtrack in, long before it is out of steps.
head -c 6000000 /dev/zero | tr '\0' a > "$RXF"
"$BIN" --replace --dry-run --regex=pcre '(a|c)*b' X "$RXF" >/dev/null 2>&1
assert_rc '--replace --regex=pcre out of backtracking room' 2 $?
rm -f "$RXF" "$RXF.2"

echo "$PASS passed, $FAIL failed ($((PASS + FAIL)) total)"
[ "$FAIL" = "0" ] || exit 1
