#!/usr/bin/env python3
"""End-to-end smoke test for cyim's main loop.

Spawns cyim under a real PTY (so tty_raw succeeds), drives a recorded key
sequence, then asserts the on-disk file matches the expected post-edit state.

This is the bite-8 deliverable: the .tcyr suite already proves every editor
component in isolation; this script proves the TTY plumbing and main loop
connect them correctly.

Run: python3 tests/integration_smoke.py
"""
import os
import pty
import random
import select
import subprocess
import sys
import tempfile
import time

CYIM = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "build", "cyim")
FIXTURE = "/tmp/cyim-smoke-fixture.txt"


def drive(keys: bytes, fixture_initial: bytes, timeout: float = 3.0,
          fixture_path: str = FIXTURE) -> bytes:
    """Spawn cyim against `fixture_path` under a PTY, send `keys`, wait for exit.
    Returns the post-run file content."""
    with open(fixture_path, "wb") as f:
        f.write(fixture_initial)

    pid, fd = pty.fork()
    if pid == 0:
        # Child: exec cyim. PTY is wired to stdin/stdout/stderr.
        os.execv(CYIM, [CYIM, fixture_path])

    # Parent: pump keys, drain output until child exits.
    deadline = time.time() + timeout
    sent = 0
    sink = bytearray()
    while True:
        if time.time() > deadline:
            os.kill(pid, 9)
            raise TimeoutError(f"cyim did not exit within {timeout}s")
        # Reap?
        try:
            wpid, status = os.waitpid(pid, os.WNOHANG)
            if wpid == pid:
                # Drain anything left.
                try:
                    while True:
                        chunk = os.read(fd, 4096)
                        if not chunk:
                            break
                        sink.extend(chunk)
                except OSError:
                    pass
                rc = os.waitstatus_to_exitcode(status)
                if rc != 0:
                    raise RuntimeError(f"cyim exited {rc}; output: {bytes(sink)!r}")
                break
        except ChildProcessError:
            break

        ready_r, ready_w, _ = select.select([fd], [fd] if sent < len(keys) else [], [], 0.05)
        if fd in ready_r:
            try:
                chunk = os.read(fd, 4096)
                if chunk:
                    sink.extend(chunk)
            except OSError:
                pass
        if fd in ready_w and sent < len(keys):
            n = os.write(fd, keys[sent:sent + 1])  # one byte at a time, like a real TTY
            sent += n
            time.sleep(0.01)  # let cyim consume the byte before sending the next

    drive.last_pty_output = bytes(sink)
    with open(fixture_path, "rb") as f:
        return f.read()


def assert_eq(actual, expected, name):
    if actual == expected:
        print(f"  PASS: {name}")
    else:
        print(f"  FAIL: {name}\n    expected: {expected!r}\n    actual:   {actual!r}")
        return False
    return True


def _lines_of(data):
    """`data` split into lines that keep their newline; the last may lack one."""
    out, start = [], 0
    for i, c in enumerate(data):
        if c == 10:
            out.append(data[start:i + 1])
            start = i + 1
    if start < len(data):
        out.append(data[start:])
    return out


def _model_lines(data, ranges):
    """The file --replace-lines / --batch-lines should leave: each (a, b, new)
    replaces lines a..b of the ORIGINAL, NEW gaining a newline when it lacks
    one, unless the range ends at a last line that has none."""
    lines = _lines_of(data)
    out, nxt = [], 1
    for a, b, new in sorted(ranges):
        out.extend(lines[nxt - 1:a - 1])
        last_noeol = b == len(lines) and not lines[-1].endswith(b"\n")
        if new:
            out.append(new)
            if not new.endswith(b"\n") and not last_noeol:
                out.append(b"\n")
        nxt = b + 1
    out.extend(lines[nxt - 1:])
    return b"".join(out)


def line_verbs_model():
    """--replace-lines and --batch-lines (1.12.3) against _model_lines: 300
    random files (empty lines, tabs, random final newline) and random edits,
    single and batched (triples shuffled), plus invalid ones (range past the
    end, wrong FIRST, overlapping ranges) that must exit 4 / 6 / 2 and leave
    the file byte-identical. Returns True when every case agrees."""
    rnd = random.Random(0x11DE5)
    path = "/tmp/cyim-lines-model.txt"
    words = [b"", b"a", b"bb", b"  x = 1;", b"tab\there", b"a"]
    ok = True

    def rand_new():
        n = rnd.randint(0, 3)
        new = b"\n".join(rnd.choice(words) for _ in range(n))
        if n and rnd.random() < 0.5:
            new += b"\n"
        return new

    for it in range(300):
        data = b"\n".join(rnd.choice(words) for _ in range(rnd.randint(0, 30)))
        if data and rnd.random() < 0.7:
            data += b"\n"
        lines = _lines_of(data)
        n = len(lines)
        with open(path, "wb") as f:
            f.write(data)

        def first(a):
            ln = lines[a - 1]
            return ln[:-1] if ln.endswith(b"\n") else ln

        roll = rnd.random()
        if n == 0 or roll < 0.15:
            # Invalid: must be refused, file untouched.
            if n == 0 or rnd.random() < 0.5:
                a = max(n, 1)
                args = [CYIM, "--replace-lines", f"{a}:{n + 1 + rnd.randint(0, 3)}".encode(), b"-", path.encode(),
                        b"--expect-first=" + (first(a) if n else b"")]
                want_rc = 4
            else:
                a = rnd.randint(1, n)
                args = [CYIM, "--replace-lines", f"{a}:{a}".encode(), b"-", path.encode(),
                        b"--expect-first=" + first(a) + b"Z"]
                want_rc = 6
            p = subprocess.run(args, input=b"X\n", capture_output=True)
            with open(path, "rb") as f:
                got = f.read()
            if p.returncode != want_rc or got != data:
                print(f"  FAIL: lines model case {it}: invalid edit gave rc {p.returncode} (want {want_rc}), "
                      f"file changed = {got != data}")
                ok = False
        elif roll < 0.55:
            a = rnd.randint(1, n)
            b = rnd.randint(a, n)
            new = rand_new()
            p = subprocess.run([CYIM, "--replace-lines", f"{a}:{b}".encode(), b"-", path.encode(),
                                b"--expect-first=" + first(a)], input=new, capture_output=True)
            with open(path, "rb") as f:
                got = f.read()
            want = _model_lines(data, [(a, b, new)])
            if p.returncode != 0 or got != want:
                print(f"  FAIL: lines model case {it}: --replace-lines {a}:{b} rc {p.returncode}; "
                      f"got {got!r}, want {want!r}")
                ok = False
        else:
            # Non-overlapping ranges, sent in shuffled order.
            cuts = sorted(rnd.sample(range(1, n + 1), min(n, 2 * rnd.randint(1, 4))))
            ranges = [(cuts[i], cuts[i + 1], rand_new()) for i in range(0, len(cuts) - 1, 2)]
            if not ranges:
                ranges = [(1, 1, rand_new())]
            overlap = len(ranges) > 1 and rnd.random() < 0.2
            sent = list(ranges)
            if overlap:
                a0, b0, n0 = sent[0]
                sent.append((b0, b0, b"Q\n"))
            rnd.shuffle(sent)
            stdin = b"".join(f"{a}:{b}".encode() + b"\0" + first(a) + b"\0" + new + b"\0" for a, b, new in sent)
            p = subprocess.run([CYIM, "--batch-lines", path.encode()], input=stdin, capture_output=True)
            with open(path, "rb") as f:
                got = f.read()
            want_rc, want = (2, data) if overlap else (0, _model_lines(data, ranges))
            if p.returncode != want_rc or got != want:
                print(f"  FAIL: lines model case {it}: --batch-lines {sent} rc {p.returncode} (want {want_rc}); "
                      f"got {got!r}, want {want!r}")
                ok = False
    try:
        os.unlink(path)
    except OSError:
        pass
    return ok


def main():
    if not os.path.exists(CYIM):
        print(f"error: {CYIM} not found. Run `cyrius build src/main.cyr build/cyim` first.")
        return 1

    ok = True

    print("=== :q on clean buffer exits 0 without modifying file ===")
    out = drive(b":q\r", b"hello\n")
    ok &= assert_eq(out, b"hello\n", "fixture unchanged")

    print("=== iEDIT<Esc>:wq writes 'EDIThello\\n' ===")
    out = drive(b"iEDIT\x1b:wq\r", b"hello\n")
    ok &= assert_eq(out, b"EDIThello\n", "buffer prepended with 'EDIT'")

    print("=== A<append><Esc>:wq writes 'hello!!\\n' ===")
    # `A` pre-positions cursor at the '\n'. Insert '!!' before it.
    out = drive(b"A!!\x1b:wq\r", b"hello\n")
    ok &= assert_eq(out, b"hello!!\n", "appended '!!' before newline")

    print("=== xx (delete first two chars) :wq writes 'llo\\n' ===")
    out = drive(b"xx:wq\r", b"hello\n")
    ok &= assert_eq(out, b"llo\n", "deleted first two chars via x x")

    print("=== :q on dirty buffer is refused; :q! quits without saving ===")
    out = drive(b"iJUNK\x1b:q\r:q!\r", b"original\n")
    ok &= assert_eq(out, b"original\n", "dirty :q refused, :q! discards")

    print("=== Cyrius file: ANSI fg escapes appear in PTY output ===")
    cyr_fixture = "/tmp/cyim-smoke-fixture.cyr"
    drive(b":q!\r", b"var x = 42\n", fixture_path=cyr_fixture)
    pty_out = drive.last_pty_output
    # The keyword "var" should produce an ANSI fg escape ESC[38;5;141m
    # (purple, per render.cyr's theme_token_color). Look for that exact
    # sequence anywhere in the captured PTY output.
    needle = b"\x1b[38;5;141m"
    if needle in pty_out:
        print("  PASS: ESC[38;5;141m (keyword fg) present in render output")
    else:
        print(f"  FAIL: keyword fg escape not found in {len(pty_out)} bytes of PTY output")
        ok = False
    # And the trailing reset.
    if b"\x1b[0m" in pty_out:
        print("  PASS: ESC[0m (reset) present in render output")
    else:
        print("  FAIL: reset escape not found in PTY output")
        ok = False

    print("=== M4 search + undo: /foo<Enter> jumps cursor; u rolls back an edit ===")
    # Layout (positions of "foo"):  alpha foo beta foo gamma foo
    #                                     6      15     25
    # Drive: /foo<Enter> i_X<Esc> u :wq
    # After the edit the cursor is on the 'foo' that we modified, then `u`
    # rolls it back, so the saved file should match the fixture.
    out = drive(
        b"/foo\riX\x1bu:wq\r",
        b"alpha foo beta foo gamma\n",
    )
    ok &= assert_eq(out, b"alpha foo beta foo gamma\n", "search + edit + undo + save = identity")

    print("=== M4 . repeat: insert once, repeat at new cursor ===")
    # Drive: iAB<Esc> $ a CD<Esc> 0 . :wq
    # Result expected: AB at start; CD appended at end of original line; then
    # `.` at start re-runs the LAST insert ("a CD<Esc>") at cursor 0:
    #   `a` advances cursor by 1 (past 'A'), inserts 'C' 'D' at pos 1, Esc.
    # Final buffer: "ACDB hello CD\n" wait — let's compute precisely.
    #   Initial:  "hello\n"   cursor 0
    #   iAB<Esc>: "ABhello\n" cursor 1 (on 'B')
    #   $:         cursor 6 (line_end of "ABhello")
    #   aCD<Esc>:  cursor advances to 7, inserts CD, Esc steps back: "ABhelloCD\n" cursor 8
    #   0:         cursor 0 (line_start)
    #   .:         replay "aCD<Esc>" at cursor 0:
    #              `a` -> cursor 1 (past 'A'), insert 'C' 'D' at 1: "ACDBhelloCD\n" cursor 3
    #   :wq saves "ACDBhelloCD\n"
    out = drive(
        b"iAB\x1b$aCD\x1b0.:wq\r",
        b"hello\n",
    )
    ok &= assert_eq(out, b"ACDBhelloCD\n", ". repeat replays last insert at new cursor")

    print("=== M4 visual + d: vlld removes 3 chars; p pastes them ===")
    # Drive: v l l d p  :wq
    # Initial: "abcdef\n" cursor 0 (on 'a')
    # vlld: visual select a,b,c (3 chars), d deletes, register holds "abc"
    #       buffer: "def\n" cursor 0
    # p: paste after cursor — cursor advances to 1 (between 'd' and 'e'),
    #    inserts "abc" → "dabcef\n" cursor 3
    # :wq saves "dabcef\n"
    out = drive(
        b"vlld" + b"p:wq\r",
        b"abcdef\n",
    )
    ok &= assert_eq(out, b"dabcef\n", "vlld then p produces 'dabcef'")

    print("=== --write: stdin replaces file content ===")
    import subprocess
    write_fixture = "/tmp/cyim-write-fixture.txt"
    with open(write_fixture, "wb") as f:
        f.write(b"OLD CONTENT\n")
    proc = subprocess.run(
        [CYIM, "--write", write_fixture],
        input=b"replaced\n",
        timeout=5,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --write exited {proc.returncode}")
        ok = False
    else:
        with open(write_fixture, "rb") as f:
            ok &= assert_eq(f.read(), b"replaced\n", "--write replaces file with stdin")

    print("=== --write --wc: prints `wc <file>` after success ===")
    wc_fixture = "/tmp/cyim-wc-fixture.txt"
    payload = b"hello world\nfoo bar baz\n"
    proc = subprocess.run(
        [CYIM, "--write", "--wc", wc_fixture],
        input=payload,
        capture_output=True,
        timeout=5,
    )
    expected = f"2 5 {len(payload)} {wc_fixture}\n".encode()
    if proc.returncode != 0:
        print(f"  FAIL: --write --wc exited {proc.returncode}")
        ok = False
    else:
        ok &= assert_eq(proc.stdout, expected, "--wc prints '<lines> <words> <bytes> <file>'")
        with open(wc_fixture, "rb") as f:
            ok &= assert_eq(f.read(), payload, "--wc still wrote payload to file")

    print("=== --write --wc=l: prints `wc -l <file>` after success ===")
    proc = subprocess.run(
        [CYIM, "--write", "--wc=l", wc_fixture],
        input=payload,
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --write --wc=l exited {proc.returncode}")
        ok = False
    else:
        ok &= assert_eq(proc.stdout, f"2 {wc_fixture}\n".encode(), "--wc=l prints '<lines> <file>'")

    print("=== --write --wc=long: alias for --wc=l ===")
    proc = subprocess.run(
        [CYIM, "--write", "--wc=long", wc_fixture],
        input=payload,
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --write --wc=long exited {proc.returncode}")
        ok = False
    else:
        ok &= assert_eq(proc.stdout, f"2 {wc_fixture}\n".encode(), "--wc=long matches --wc=l")

    print("=== --replace: unique OLD substitutes; non-unique exits 5 ===")
    repl_fixture = "/tmp/cyim-replace-fixture.txt"
    # Unique-mode success
    with open(repl_fixture, "wb") as f:
        f.write(b"alpha foo bravo\n")
    proc = subprocess.run([CYIM, "--replace", b"foo", b"BAR", repl_fixture], timeout=5)
    if proc.returncode != 0:
        print(f"  FAIL: --replace exited {proc.returncode}")
        ok = False
    else:
        with open(repl_fixture, "rb") as f:
            ok &= assert_eq(f.read(), b"alpha BAR bravo\n", "--replace substituted unique OLD")
    # Non-unique exits 5; file untouched
    with open(repl_fixture, "wb") as f:
        f.write(b"foo and foo\n")
    proc = subprocess.run([CYIM, "--replace", b"foo", b"BAR", repl_fixture], timeout=5,
                          capture_output=True)
    if proc.returncode != 5:
        print(f"  FAIL: --replace on non-unique OLD exited {proc.returncode}, expected 5")
        ok = False
    else:
        print("  PASS: --replace on non-unique OLD exits 5")
    with open(repl_fixture, "rb") as f:
        ok &= assert_eq(f.read(), b"foo and foo\n", "--replace left file untouched on refusal")

    print("=== --replace-all: substitutes every occurrence ===")
    with open(repl_fixture, "wb") as f:
        f.write(b"foo and foo and foo\n")
    proc = subprocess.run([CYIM, "--replace-all", b"foo", b"BAR", repl_fixture], timeout=5)
    if proc.returncode != 0:
        print(f"  FAIL: --replace-all exited {proc.returncode}")
        ok = False
    else:
        with open(repl_fixture, "rb") as f:
            ok &= assert_eq(f.read(), b"BAR and BAR and BAR\n", "--replace-all hits every match")

    print("=== BUG-001 — --replace handles NEW arg larger than 4 KB ===")
    # Pre-1.0.2, cyrius's lib/args.cyr read /proc/self/cmdline into a
    # 4096 B stack buffer; total cmdline >4 KB silently truncated argv,
    # so --replace fell through to "usage" error (exit 2). Workaround
    # in src/cli.cyr re-reads cmdline into a 2 MB heap buffer.
    bug001_fixture = "/tmp/cyim-bug001-fixture.txt"
    with open(bug001_fixture, "wb") as f:
        f.write(b"line1\nMARKER\nline3\n")
    big_new_8k = b"X" * 8192
    proc = subprocess.run(
        [CYIM, "--replace", b"MARKER", big_new_8k, bug001_fixture],
        timeout=5,
        capture_output=True,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --replace 8 KB NEW exited {proc.returncode}; stderr: {proc.stderr!r}")
        ok = False
    else:
        with open(bug001_fixture, "rb") as f:
            content = f.read()
        ok &= assert_eq(content, b"line1\n" + big_new_8k + b"\nline3\n",
                        "--replace handled 8 KB NEW arg correctly")

    with open(bug001_fixture, "wb") as f:
        f.write(b"line1\nMARKER\nline3\n")
    big_new_64k = b"Y" * 65536
    proc = subprocess.run(
        [CYIM, "--replace", b"MARKER", big_new_64k, bug001_fixture],
        timeout=5,
        capture_output=True,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --replace 64 KB NEW exited {proc.returncode}; stderr: {proc.stderr!r}")
        ok = False
    else:
        with open(bug001_fixture, "rb") as f:
            content = f.read()
        ok &= assert_eq(content, b"line1\n" + big_new_64k + b"\nline3\n",
                        "--replace handled 64 KB NEW arg correctly")

    print("=== --headless: read keystrokes from stdin, no PTY required ===")
    # The headless drive doesn't need pty.fork — it reads stdin directly
    # and never touches termios. Agent-friendly: just pipe bytes.
    headless_fixture = "/tmp/cyim-headless-fixture.txt"
    with open(headless_fixture, "wb") as f:
        f.write(b"hello\n")
    proc = subprocess.run(
        [CYIM, "--headless", headless_fixture],
        input=b"iEDIT\x1b:wq\r",
        timeout=5,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --headless exited {proc.returncode}")
        ok = False
    else:
        with open(headless_fixture, "rb") as f:
            content = f.read()
        ok &= assert_eq(content, b"EDIThello\n", "--headless iEDIT<Esc>:wq writes 'EDIThello'")

    print("=== --headless: key sequences decode the same wherever an 8-byte read cuts them (v1.11.0) ===")
    # --headless reads stdin 8 bytes at a time. These two inputs differ only in
    # where the read boundaries fall: in the first, `ESC [ D ESC [ 3 ~ ESC` is
    # one whole read; in the second, the first read ENDS on the ESC of
    # `ESC [ D`. Both type, then Left, then Delete, then :wq.
    # 1.10.1 wrote 'hello123456~7' and 'hello123456' respectively.
    cases = (
        (b"A1234567\x1b[D\x1b[3~\x1b:wq\r", b"hello123456\n", "sequences whole in one read"),
        (b"A123456\x1b[D\x1b[3~\x1b:wq\r", b"hello12345\n", "a sequence cut by the read boundary"),
    )
    for keys, expect, label in cases:
        with open(headless_fixture, "wb") as f:
            f.write(b"hello\n")
        proc = subprocess.run([CYIM, "--headless", headless_fixture], input=keys, timeout=5)
        with open(headless_fixture, "rb") as f:
            content = f.read()
        if proc.returncode != 0:
            print(f"  FAIL: --headless ({label}) exited {proc.returncode}")
            ok = False
        else:
            ok &= assert_eq(content, expect, f"--headless Left + Delete, {label}")

    # 1.13.1 — BUG-007's SS3 rule is the interactive loop's alone. Even when a
    # --headless read is exactly `ESC O P`, an agent's <Esc>O is the command.
    with open(headless_fixture, "wb") as f:
        f.write(b"hello\n")
    hp = subprocess.Popen([CYIM, "--headless", headless_fixture], stdin=subprocess.PIPE)
    hp.stdin.write(b"\x1bOP"); hp.stdin.flush()
    time.sleep(0.3)                        # let that be a read of its own
    hp.stdin.write(b"\x1b:wq\r"); hp.stdin.close()
    hrc = hp.wait(timeout=5)
    with open(headless_fixture, "rb") as f:
        content = f.read()
    ok &= assert_eq((hrc, content), (0, b"P\nhello\n"),
                    "--headless: a read of exactly ESC O P is still <Esc>O + 'P'")

    print("=== --grep: emit FILE:N:LINE for every line containing PATTERN ===")
    grep_fixture = "/tmp/cyim-grep-fixture.txt"
    with open(grep_fixture, "wb") as f:
        f.write(b"alpha foo\nbeta bar\ngamma foo\ndelta\n")
    proc = subprocess.run(
        [CYIM, "--grep", "foo", grep_fixture],
        capture_output=True,
        timeout=5,
    )
    expected = (
        f"{grep_fixture}:1:alpha foo\n"
        f"{grep_fixture}:3:gamma foo\n"
    ).encode()
    if proc.returncode != 0:
        print(f"  FAIL: --grep hit exited {proc.returncode}; stderr: {proc.stderr!r}")
        ok = False
    else:
        ok &= assert_eq(proc.stdout, expected, "--grep emits FILE:N:LINE for each match")

    print("=== --grep: no match exits 1 with empty stdout ===")
    proc = subprocess.run(
        [CYIM, "--grep", "zzzzz", grep_fixture],
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 1:
        print(f"  FAIL: --grep no-match exited {proc.returncode}, expected 1")
        ok = False
    else:
        ok &= assert_eq(proc.stdout, b"", "--grep no-match produces empty stdout")

    print("=== --grep: missing args exits 2 ===")
    proc = subprocess.run([CYIM, "--grep"], capture_output=True, timeout=5)
    if proc.returncode != 2:
        print(f"  FAIL: --grep no-args exited {proc.returncode}, expected 2")
        ok = False
    else:
        print("  PASS: --grep with no args exits 2")

    print("=== --grep: file not found exits 3 ===")
    proc = subprocess.run(
        [CYIM, "--grep", "x", "/tmp/cyim-grep-does-not-exist.txt"],
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 3:
        print(f"  FAIL: --grep missing file exited {proc.returncode}, expected 3")
        ok = False
    else:
        print("  PASS: --grep missing file exits 3")

    print("=== --grep: empty pattern exits 2 ===")
    proc = subprocess.run(
        [CYIM, "--grep", "", grep_fixture],
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 2:
        print(f"  FAIL: --grep empty pattern exited {proc.returncode}, expected 2")
        ok = False
    else:
        print("  PASS: --grep empty pattern exits 2")

    print("=== --grep: file without trailing newline still emits last line ===")
    no_nl_fixture = "/tmp/cyim-grep-nonl.txt"
    with open(no_nl_fixture, "wb") as f:
        f.write(b"alpha\nbeta MARK")  # no trailing \n
    proc = subprocess.run(
        [CYIM, "--grep", "MARK", no_nl_fixture],
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --grep no-trailing-nl exited {proc.returncode}")
        ok = False
    else:
        ok &= assert_eq(proc.stdout, f"{no_nl_fixture}:2:beta MARK\n".encode(),
                        "--grep matches final line without trailing newline")

    print("=== --write --expect: post-save assertion (must contain) ===")
    expect_fixture = "/tmp/cyim-expect-fixture.txt"
    # Pass: pattern present in stdin → exit 0, file saved
    proc = subprocess.run(
        [CYIM, "--write", "--expect=KEEP", expect_fixture],
        input=b"line with KEEP marker\n",
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --write --expect (pass) exited {proc.returncode}; stderr: {proc.stderr!r}")
        ok = False
    else:
        with open(expect_fixture, "rb") as f:
            ok &= assert_eq(f.read(), b"line with KEEP marker\n",
                            "--write --expect (matched) saves file")
    # Fail: pattern absent → exit 6 (file is still saved per spec — assertion is on result)
    proc = subprocess.run(
        [CYIM, "--write", "--expect=MISSING", expect_fixture],
        input=b"this stdin lacks the marker\n",
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 6:
        print(f"  FAIL: --write --expect (miss) exited {proc.returncode}, expected 6")
        ok = False
    else:
        print("  PASS: --write --expect mismatch exits 6")

    print("=== --write --expect-not: post-save assertion (must not contain) ===")
    proc = subprocess.run(
        [CYIM, "--write", "--expect-not=DEAD_SYMBOL", expect_fixture],
        input=b"clean rewrite\n",
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --write --expect-not (pass) exited {proc.returncode}; stderr: {proc.stderr!r}")
        ok = False
    else:
        with open(expect_fixture, "rb") as f:
            ok &= assert_eq(f.read(), b"clean rewrite\n",
                            "--write --expect-not (absent) saves file")
    proc = subprocess.run(
        [CYIM, "--write", "--expect-not=DEAD_SYMBOL", expect_fixture],
        input=b"oops DEAD_SYMBOL slipped in\n",
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 6:
        print(f"  FAIL: --write --expect-not (hit) exited {proc.returncode}, expected 6")
        ok = False
    else:
        print("  PASS: --write --expect-not hit exits 6")

    print("=== --write --wc --expect composes (modifier order independent) ===")
    payload = b"three\nshort\nlines\n"
    proc = subprocess.run(
        [CYIM, "--write", "--wc", "--expect=lines", expect_fixture],
        input=payload,
        capture_output=True,
        timeout=5,
    )
    expected = f"3 3 {len(payload)} {expect_fixture}\n".encode()
    if proc.returncode != 0:
        print(f"  FAIL: --write --wc --expect (composed) exited {proc.returncode}; stderr: {proc.stderr!r}")
        ok = False
    else:
        ok &= assert_eq(proc.stdout, expected, "--wc + --expect compose, both honored")
    # Reverse modifier order — same result
    proc = subprocess.run(
        [CYIM, "--write", "--expect=lines", "--wc", expect_fixture],
        input=payload,
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --write --expect --wc (reverse order) exited {proc.returncode}")
        ok = False
    else:
        ok &= assert_eq(proc.stdout, expected,
                        "--expect + --wc (reversed order) gives same wc output")

    print("=== --replace --expect-1: assert OLD count == 1 ===")
    repl_expect = "/tmp/cyim-replace-expect.txt"
    with open(repl_expect, "wb") as f:
        f.write(b"alpha OLD bravo\n")
    proc = subprocess.run(
        [CYIM, "--replace", "--expect-1", "OLD", "NEW", repl_expect],
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --replace --expect-1 (count=1) exited {proc.returncode}; stderr: {proc.stderr!r}")
        ok = False
    else:
        with open(repl_expect, "rb") as f:
            ok &= assert_eq(f.read(), b"alpha NEW bravo\n",
                            "--replace --expect-1 substitutes when count matches")
    # --expect-1 with count=0 → exit 6
    with open(repl_expect, "wb") as f:
        f.write(b"no marker here\n")
    proc = subprocess.run(
        [CYIM, "--replace", "--expect-1", "OLD", "NEW", repl_expect],
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 6:
        print(f"  FAIL: --replace --expect-1 (count=0) exited {proc.returncode}, expected 6")
        ok = False
    else:
        with open(repl_expect, "rb") as f:
            ok &= assert_eq(f.read(), b"no marker here\n",
                            "--replace --expect-1 (count=0) leaves file untouched")

    print("=== --replace-all --expect-N: assert exact pre-sub count ===")
    with open(repl_expect, "wb") as f:
        f.write(b"OLD OLD OLD\n")
    proc = subprocess.run(
        [CYIM, "--replace-all", "--expect-N=3", "OLD", "NEW", repl_expect],
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --replace-all --expect-N=3 (count=3) exited {proc.returncode}")
        ok = False
    else:
        with open(repl_expect, "rb") as f:
            ok &= assert_eq(f.read(), b"NEW NEW NEW\n",
                            "--replace-all --expect-N=3 substitutes all when count matches")
    # Mismatch
    with open(repl_expect, "wb") as f:
        f.write(b"OLD OLD\n")
    proc = subprocess.run(
        [CYIM, "--replace-all", "--expect-N=3", "OLD", "NEW", repl_expect],
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 6:
        print(f"  FAIL: --replace-all --expect-N=3 (count=2) exited {proc.returncode}, expected 6")
        ok = False
    else:
        with open(repl_expect, "rb") as f:
            ok &= assert_eq(f.read(), b"OLD OLD\n",
                            "--replace-all --expect-N mismatch leaves file untouched")

    print("=== --replace --expect-N=0: defensive no-op assertion ===")
    with open(repl_expect, "wb") as f:
        f.write(b"clean file, no marker\n")
    proc = subprocess.run(
        [CYIM, "--replace", "--expect-N=0", "MARKER", "X", repl_expect],
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 0:
        print(f"  FAIL: --replace --expect-N=0 (count=0) exited {proc.returncode}")
        ok = False
    else:
        with open(repl_expect, "rb") as f:
            ok &= assert_eq(f.read(), b"clean file, no marker\n",
                            "--replace --expect-N=0 (count=0) is a clean no-op")
    # --expect-N=0 fails when MARKER is present
    with open(repl_expect, "wb") as f:
        f.write(b"oh no, MARKER appeared\n")
    proc = subprocess.run(
        [CYIM, "--replace", "--expect-N=0", "MARKER", "X", repl_expect],
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 6:
        print(f"  FAIL: --replace --expect-N=0 (count=1) exited {proc.returncode}, expected 6")
        ok = False
    else:
        print("  PASS: --replace --expect-N=0 (count>0) exits 6")

    print("=== --replace --expect-N: malformed value exits 2 ===")
    proc = subprocess.run(
        [CYIM, "--replace", "--expect-N=abc", "OLD", "NEW", repl_expect],
        capture_output=True,
        timeout=5,
    )
    if proc.returncode != 2:
        print(f"  FAIL: --replace --expect-N=abc exited {proc.returncode}, expected 2")
        ok = False
    else:
        print("  PASS: --replace --expect-N=<non-int> exits 2")

    print("=== M3 multi-window: 3 files in 2 splits, navigate, :q cascades ===")
    file_a = "/tmp/cyim-smoke-a.cyr"
    file_b = "/tmp/cyim-smoke-b.cyr"
    file_c = "/tmp/cyim-smoke-c.cyr"
    with open(file_a, "wb") as f:
        f.write(b"# file A\nvar a = 1\n")
    with open(file_b, "wb") as f:
        f.write(b"# file B\nvar b = 2\n")
    with open(file_c, "wb") as f:
        f.write(b"# file C\nvar c = 3\n")
    # Open A, vsplit, :e B (loads B in active leaf), Ctrl-w l (right),
    # :sp (horizontal split), :e C in new leaf, then :q :q :q :q to
    # close all four leaves and exit.
    seq = b""
    seq += b":vsp\r"
    seq += b":e " + file_b.encode() + b"\r"
    seq += b"\x17l"                     # Ctrl-w l (move right)
    seq += b":sp\r"
    seq += b":e " + file_c.encode() + b"\r"
    seq += b":q\r"                       # close current leaf
    seq += b":q\r"
    seq += b":q\r"
    seq += b":q\r"
    drive(seq, b"# file A\nvar a = 1\n", fixture_path=file_a)
    pty_out = drive.last_pty_output
    # Each filename should have appeared in the per-leaf status line at
    # some point during the multi-window phase.
    if file_a.encode() in pty_out:
        print(f"  PASS: '{file_a}' appears in render stream")
    else:
        print(f"  FAIL: '{file_a}' not found in PTY output")
        ok = False
    if file_b.encode() in pty_out:
        print(f"  PASS: '{file_b}' appears in render stream")
    else:
        print(f"  FAIL: '{file_b}' not found in PTY output")
        ok = False
    if file_c.encode() in pty_out:
        print(f"  PASS: '{file_c}' appears in render stream")
    else:
        print(f"  FAIL: '{file_c}' not found in PTY output")
        ok = False
    # Active-leaf reverse-video escape should fire at some point.
    if b"\x1b[7m" in pty_out:
        print("  PASS: ESC[7m (active-leaf reverse video) present")
    else:
        print("  FAIL: active-leaf reverse video missing")
        ok = False

    # ── v1.10.0 — terminal geometry and live resize ──────────────────────
    #
    # Both halves need a REAL pty with a settable window size, which is why
    # they live here rather than in a .tcyr: `_query_winsize` reads fd 0, and
    # under `cyrius test` fd 0 is not a terminal, so the unit suite can only
    # assert the fallback contract.
    print()
    print("=== v1.10.0 terminal geometry ===")
    import fcntl, termios, struct, signal, re, subprocess

    geom_fixture = "".join("L%02d " % i + "x" * 95 + "\n" for i in range(60))

    def run_sized(rows, cols, resize_to=None):
        """Launch cyim on a pty of the given size. If resize_to is set,
        resize + SIGWINCH partway through WITHOUT sending a keystroke and
        return the bytes emitted after that point."""
        path = "/tmp/cyim-geom-smoke.txt"
        with open(path, "w") as fh:
            fh.write(geom_fixture)
        m, sl = pty.openpty()
        fcntl.ioctl(sl, termios.TIOCSWINSZ, struct.pack("HHHH", rows, cols, 0, 0))
        pid = os.fork()
        if pid == 0:
            os.setsid()
            fcntl.ioctl(sl, termios.TIOCSCTTY, 0)
            os.dup2(sl, 0); os.dup2(sl, 1); os.dup2(sl, 2)
            os.close(m); os.close(sl)
            os.execv(CYIM, [CYIM, path])
        os.close(sl)
        fcntl.fcntl(m, fcntl.F_SETFL, os.O_NONBLOCK)

        def drain(sec):
            buf = b""; t0 = time.time()
            while time.time() - t0 < sec:
                try:
                    buf += os.read(m, 65536)
                except BlockingIOError:
                    time.sleep(0.02)
                except OSError:
                    break
            return buf

        first = drain(0.6)
        after = b""
        if resize_to is not None:
            fcntl.ioctl(m, termios.TIOCSWINSZ,
                        struct.pack("HHHH", resize_to[0], resize_to[1], 0, 0))
            os.kill(pid, signal.SIGWINCH)
            after = drain(0.8)
        try:
            os.write(m, b"\x1b:q!\r")
        except OSError:
            pass
        drain(0.4)
        try:
            os.waitpid(pid, 0)
        except ChildProcessError:
            pass
        os.close(m)
        return first, after

    def n_lines(b):
        return len(set(re.findall(rb"L(\d\d) ", b)))

    # Geometry is honoured, not hardcoded to 24x80.
    small, _ = run_sized(12, 40)
    large, _ = run_sized(50, 200)
    if n_lines(large) > n_lines(small):
        print(f"  PASS: taller terminal draws more lines ({n_lines(small)} -> {n_lines(large)})")
    else:
        print(f"  FAIL: geometry ignored ({n_lines(small)} vs {n_lines(large)} lines)")
        ok = False

    widest = lambda b: max((len(x) for x in re.findall(rb"x+", b)), default=0)
    if widest(small) < widest(large):
        print(f"  PASS: wider terminal draws wider lines ({widest(small)} -> {widest(large)})")
    else:
        print(f"  FAIL: width ignored ({widest(small)} vs {widest(large)})")
        ok = False

    # An absurd u16 geometry must be clamped, not crash or hang. ws_col is
    # u16, so a terminal is free to claim this.
    huge, _ = run_sized(65535, 65535)
    if len(huge) > 0 and n_lines(huge) > 0:
        print(f"  PASS: 65535x65535 clamped and rendered ({n_lines(huge)} lines)")
    else:
        print("  FAIL: absurd geometry produced no render")
        ok = False

    # Live resize: repaint on SIGWINCH with NO keystroke.
    before, after = run_sized(24, 80, resize_to=(50, 200))
    if n_lines(after) > n_lines(before):
        print(f"  PASS: repaints on SIGWINCH without a keystroke "
              f"({n_lines(before)} -> {n_lines(after)} lines)")
    else:
        print(f"  FAIL: no live repaint ({n_lines(before)} -> {n_lines(after)}, "
              f"{len(after)} bytes after resize)")
        ok = False

    try:
        os.unlink("/tmp/cyim-geom-smoke.txt")
    except OSError:
        pass

    # ── 1.13.1 — the view follows the cursor ─────────────────────────────
    #
    # Through 1.13.0 every frame drew from line 0: on a 24-row terminal `G`,
    # PgDn, 40 `j`s and the arrow keys a mouse wheel sends all left L000-L021
    # on screen. Run against the 1.13.0 binary, 8 of these 11 fail; the three
    # that pass (start, gg, PgUp) are the ones whose answer is the first screen.
    print()
    print("=== 1.13.1 the view follows the cursor ===")
    view_fixture = "".join("L%03d line\n" % i for i in range(100))
    view_path = "/tmp/cyim-view-smoke.txt"
    with open(view_path, "w") as fh:
        fh.write(view_fixture)
    vm, vsl = pty.openpty()
    fcntl.ioctl(vsl, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
    vpid = os.fork()
    if vpid == 0:
        os.setsid()
        fcntl.ioctl(vsl, termios.TIOCSCTTY, 0)
        os.dup2(vsl, 0); os.dup2(vsl, 1); os.dup2(vsl, 2)
        os.close(vm); os.close(vsl)
        os.execv(CYIM, [CYIM, view_path])
    os.close(vsl)
    fcntl.fcntl(vm, fcntl.F_SETFL, os.O_NONBLOCK)

    def vdrain(sec=0.4):
        buf = b""; t0 = time.time()
        while time.time() - t0 < sec:
            try:
                buf += os.read(vm, 65536)
            except BlockingIOError:
                time.sleep(0.02)
            except OSError:
                break
        return buf

    def last_frame(out):
        """The bytes of the last full repaint in `out` (from its clear)."""
        i = out.rfind(b"\x1b[2J")
        return out[i:] if i >= 0 else out

    def view_of(keys):
        """Send `keys`, return (lines on screen, final cursor row)."""
        if keys:
            os.write(vm, keys)
        fr = last_frame(vdrain(0.6 if not keys else 0.4))
        shown = sorted(set(int(x) for x in re.findall(rb"L(\d\d\d) line", fr)))
        moves = re.findall(rb"\x1b\[(\d+);(\d+)H", fr)
        row = int(moves[-1][0]) if moves else None
        return shown, row

    def check_view(name, keys, first, last, row=None):
        global_ok = True
        shown, crow = view_of(keys)
        good = bool(shown) and shown[0] == first and shown[-1] == last and len(shown) == 22
        if row is not None:
            good = good and crow == row
        where = f"L{shown[0]:03d}-L{shown[-1]:03d}" if shown else "nothing"
        if good:
            print(f"  PASS: {name}: {where} on screen" + (f", cursor row {crow}" if row else ""))
        else:
            print(f"  FAIL: {name}: {where} on screen, cursor row {crow} "
                  f"(want L{first:03d}-L{last:03d}" + (f", row {row})" if row else ")"))
            global_ok = False
        return global_ok

    ok &= check_view("start", b"", 0, 21, row=1)
    ok &= check_view("G", b"G", 78, 99, row=22)
    ok &= check_view("gg", b"gg", 0, 21, row=1)
    ok &= check_view("PgDn", b"\x1b[6~", 20, 41, row=1)
    ok &= check_view("PgUp", b"\x1b[5~", 0, 21)
    ok &= check_view("40 j", b"j" * 40, 39, 60, row=22)
    # A wheel on the alternate screen arrives as arrow keys (most terminals'
    # alternate-scroll mode), so these two are the mouse path.
    ok &= check_view("30 Up arrows", b"\x1b[A" * 30, 30, 51, row=1)
    ok &= check_view("25 Down arrows", b"\x1b[B" * 25, 34, 55, row=22)
    ok &= check_view("Ctrl-d", b"\x04", 45, 66, row=22)
    ok &= check_view("Ctrl-u", b"\x15", 34, 55, row=22)
    ok &= check_view("Ctrl-f x5 reaches the end", b"\x06" * 5, 78, 99, row=22)
    try:
        os.write(vm, b"\x1b:q!\r")
    except OSError:
        pass
    vdrain(0.4)
    try:
        os.waitpid(vpid, 0)
    except ChildProcessError:
        pass
    os.close(vm)
    try:
        os.unlink(view_path)
    except OSError:
        pass

    # ── v1.11.0 — terminal safety, key sequences, SIGPIPE ────────────────
    #
    # Every case below FAILS against the 1.10.1 binary except the ESC-timeout
    # one, which guards the new carry path against holding an Esc forever.
    # The child resets SIGPIPE to SIG_DFL before exec: Python starts with it
    # IGNORED and an exec'd child inherits that, which would hide exactly the
    # death the SIGPIPE cases look for — `drive()` above runs cyim that way.
    print()
    print("=== v1.11.0 terminal safety, key sequences, SIGPIPE ===")
    import shutil

    def spawn111(path, stdout_fd=None, child=None, ctty=True):
        """Run `cyim path` on a new pty; `child`, if given, runs in the child
        just before the exec. With `ctty` false the pty is not its session's
        controlling terminal. Returns (pid, pty master)."""
        m, sl = pty.openpty()
        fcntl.ioctl(sl, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
        pid = os.fork()
        if pid == 0:
            os.setsid()
            if ctty:
                fcntl.ioctl(sl, termios.TIOCSCTTY, 0)
            os.dup2(sl, 0); os.dup2(sl, 2)
            os.dup2(stdout_fd if stdout_fd is not None else sl, 1)
            os.close(m); os.close(sl)
            for s in (signal.SIGPIPE, signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
                signal.signal(s, signal.SIG_DFL)
            if child is not None:
                child()
            os.execv(CYIM, [CYIM, path])
        os.close(sl)
        fcntl.fcntl(m, fcntl.F_SETFL, os.O_NONBLOCK)
        return pid, m

    def drain111(m, sec):
        buf = b""; t0 = time.time()
        while time.time() - t0 < sec:
            try:
                buf += os.read(m, 65536)
            except BlockingIOError:
                time.sleep(0.02)
            except OSError:
                break
        return buf

    def finish111(pid, m, keys=b"\x1b:q!\r", sec=0.5):
        """Send `keys`, collect output, reap. Returns (output, wait status
        or None if it had to be killed)."""
        try:
            os.write(m, keys)
        except OSError:
            pass
        out = drain111(m, sec)
        status = None
        t0 = time.time()
        while time.time() - t0 < 3:
            wpid, st = os.waitpid(pid, os.WNOHANG)
            if wpid == pid:
                status = st
                break
            time.sleep(0.05)
        if status is None:
            os.kill(pid, 9)
            os.waitpid(pid, 0)
        os.close(m)
        return out, status

    def clean_exit(st):
        return st is not None and os.WIFEXITED(st) and os.WEXITSTATUS(st) == 0

    def desc(st):
        if st is None:
            return "hung"
        if os.WIFSIGNALED(st):
            return f"killed by signal {os.WTERMSIG(st)}"
        return f"exit {os.WEXITSTATUS(st)}"

    # A file NAME is not cyim's text: it reaches the status row, and through
    # 1.10.1 an escape in it ran (here an OSC 0 window-title set).
    p111 = "/tmp/cyim-esc-\x1b]0;PWNED\x07-name.txt"
    try:
        os.unlink(p111)
    except OSError:
        pass
    pid, m = spawn111(p111)
    out = drain111(m, 0.6)
    o2, st = finish111(pid, m)
    out += o2
    if b"\x1b]0;PWNED" not in out and b"?]0;PWNED?-name" in out and clean_exit(st):
        print("  PASS: an escape in the file name is shown as '?', not run")
    else:
        print(f"  FAIL: file-name escape reached the terminal ({desc(st)})")
        ok = False

    # BUG-005: C1 controls in file CONTENT, raw and UTF-8-encoded.
    p111 = "/tmp/cyim-c1-smoke.txt"
    with open(p111, "wb") as fh:
        fh.write(b"a\xc2\x9bb\x9bc\n")
    pid, m = spawn111(p111)
    out = drain111(m, 0.6)
    o2, st = finish111(pid, m)
    out += o2
    if b"a<9b>b<9b>c" in out and b"\x9b" not in out and clean_exit(st):
        print("  PASS: C1 controls in the buffer render as <9b>; no raw 0x9B is written")
    else:
        print(f"  FAIL: C1 control reached the terminal ({desc(st)})")
        ok = False

    # BUG-003: Delete in INSERT, sent as ONE write the way a terminal sends it.
    p111 = "/tmp/cyim-del-smoke.txt"
    with open(p111, "wb") as fh:
        fh.write(b"abc\n")
    pid, m = spawn111(p111)
    drain111(m, 0.5)
    os.write(m, b"i")
    drain111(m, 0.2)
    os.write(m, b"\x1b[3~")
    drain111(m, 0.2)
    _, st = finish111(pid, m, b"\x1b:wq\r")
    with open(p111, "rb") as fh:
        got = fh.read()
    ok &= assert_eq(got, b"bc\n", "Delete in INSERT deletes under the cursor (1.10.1 wrote '~abc')")

    # The carried-ESC path: an 8-byte burst ending in ESC fills the read, so
    # the ESC is held as a possible sequence start — and must still become
    # the Esc key within ESC_SEQ_TIMEOUT_MS, with no further keystroke.
    p111 = "/tmp/cyim-esc-timeout-smoke.txt"
    with open(p111, "wb") as fh:
        fh.write(b"\n")
    pid, m = spawn111(p111)
    drain111(m, 0.5)
    os.write(m, b"iabcdef\x1b")
    out = drain111(m, 0.5)
    if out.rfind(b"-- NORMAL --") > out.rfind(b"-- INSERT --"):
        print("  PASS: a carried ESC becomes Esc after the timeout, with no keystroke")
    else:
        print("  FAIL: editor still in INSERT after a held ESC timed out")
        ok = False
    _, st = finish111(pid, m, b":wq\r")
    with open(p111, "rb") as fh:
        got = fh.read()
    ok &= assert_eq(got, b"abcdef\n", "the burst was typed, then :wq saved it")

    # 1.13.1 — BUG-007: SS3 keys are decoded when ONE read is exactly the key,
    # which is how a terminal sends them. The same bytes as three keystrokes
    # stay the vim command. The first and third cases fail against 1.13.0.
    p111 = "/tmp/cyim-ss3-smoke.txt"
    with open(p111, "wb") as fh:
        fh.write(b"abc\n")
    pid, m = spawn111(p111)
    drain111(m, 0.5)
    os.write(m, b"\x1bOP")                 # F1, one write
    drain111(m, 0.3)
    # Esc first: on 1.13.0 F1 leaves INSERT open, and a bare `:wq` would be
    # typed rather than run, the file never saved, and this case pass by
    # accident.
    _, st = finish111(pid, m, b"\x1b:wq\r")
    with open(p111, "rb") as fh:
        got = fh.read()
    ok &= assert_eq((got, clean_exit(st)), (b"abc\n", True),
                    "F1 (one write of ESC O P) does nothing (1.13.0 wrote 'P\\nabc\\n')")

    with open(p111, "wb") as fh:
        fh.write(b"abc\n")
    pid, m = spawn111(p111)
    drain111(m, 0.5)
    for k in (b"\x1b", b"O", b"P"):        # typed: three reads
        os.write(m, k)
        drain111(m, 0.2)
    _, st = finish111(pid, m, b"\x1b:wq\r")
    with open(p111, "rb") as fh:
        got = fh.read()
    ok &= assert_eq(got, b"P\nabc\n", "Esc, O, P typed separately is still <Esc>O + 'P'")

    with open(p111, "wb") as fh:
        fh.write(b"ab\ncd\n")
    pid, m = spawn111(p111)
    drain111(m, 0.5)
    os.write(m, b"\x1bOB")                 # application-cursor Down
    drain111(m, 0.3)
    os.write(m, b"x")
    drain111(m, 0.2)
    _, st = finish111(pid, m, b":wq\r")
    with open(p111, "rb") as fh:
        got = fh.read()
    ok &= assert_eq(got, b"ab\nd\n", "ESC O B is Down: x deletes on line 2")

    # 1.13.1 — BUG-008: rxvt's Shift-Delete, then a key that must survive.
    with open(p111, "wb") as fh:
        fh.write(b"abc\n")
    pid, m = spawn111(p111)
    drain111(m, 0.5)
    os.write(m, b"i")
    drain111(m, 0.2)
    os.write(m, b"\x1b[3$x")
    drain111(m, 0.3)
    _, st = finish111(pid, m, b"\x1b:wq\r")
    with open(p111, "rb") as fh:
        got = fh.read()
    ok &= assert_eq(got, b"xbc\n", "rxvt Shift-Delete deletes, and the next key is typed (1.13.0: 'abc')")

    # SIGPIPE: the language server dies mid-session; the next edit writes to
    # its stdin. 1.10.1 died (signal 13) with unsaved changes, terminal raw.
    if shutil.which("cyrius-lsp"):
        p111 = "/tmp/cyim-lsp-sigpipe-smoke.cyr"
        with open(p111, "w") as fh:
            fh.write("var x = 1;\n")
        pid, m = spawn111(p111)
        drain111(m, 0.5)
        os.write(m, b"ia")                 # first edit starts the server
        drain111(m, 1.5)
        kids = []
        for d in os.listdir("/proc"):
            if d.isdigit():
                try:
                    with open(f"/proc/{d}/stat") as fh:
                        ppid = int(fh.read().rsplit(")", 1)[1].split()[1])
                    if ppid == pid:
                        kids.append(int(d))
                except (OSError, ValueError, IndexError):
                    pass
        for k in kids:
            os.kill(k, signal.SIGKILL)
        drain111(m, 0.3)
        os.write(m, b"b")                  # didChange -> a dead pipe
        drain111(m, 0.5)
        wpid, st = os.waitpid(pid, os.WNOHANG)
        if wpid == 0 and kids:
            # A clean :wq ALSO proves the guard was drained before it was
            # closed: un-drained, the close would deliver the pending SIGPIPE.
            _, st = finish111(pid, m, b"\x1b:wq\r", 1.0)
            with open(p111) as fh:
                got = fh.read()
            if clean_exit(st) and got == "abvar x = 1;\n":
                print("  PASS: editor survives its language server dying; edits saved, exit 0")
            else:
                print(f"  FAIL: after the server died: {desc(st)}, file {got!r}")
                ok = False
        else:
            if wpid == 0:
                finish111(pid, m)
            print(f"  FAIL: editor died when its language server did ({desc(st)}; "
                  f"{len(kids)} server process(es) killed)")
            ok = False
    else:
        print("  SKIP: cyrius-lsp not on PATH — the language-server SIGPIPE case needs it")

    # The server starts with none of cyim's signals blocked, and one that does
    # not start is tried once, not at every edit (cyim-lsp 1.5.6; with 1.5.5
    # this logged eleven starts, each with SIGWINCH and SIGPIPE blocked).
    d111 = tempfile.mkdtemp(prefix="cyim-lsp-smoke-")
    log111 = os.path.join(d111, "starts")
    with open(os.path.join(d111, "cyrius-lsp"), "w") as fh:
        # Only builtins: a shell that forks blocks SIGCHLD while it does.
        fh.write("#!/bin/sh\nwhile read -r k v; do\n"
                 f'  if [ "$k" = SigBlk: ]; then echo "$v" >> {log111}; fi\n'
                 "done < /proc/self/status\n")
    os.chmod(os.path.join(d111, "cyrius-lsp"), 0o755)
    p111 = os.path.join(d111, "edit.cyr")
    with open(p111, "w") as fh:
        fh.write("var x = 1234567890;\n")

    def fake_first():
        os.environ["PATH"] = d111 + ":" + os.environ["PATH"]

    pid, m = spawn111(p111, child=fake_first)
    drain111(m, 0.5)
    for _ in range(10):
        os.write(m, b"x")
        drain111(m, 0.1)
    _, st = finish111(pid, m, b":wq\r")
    with open(p111) as fh:
        got = fh.read()
    starts = []
    if os.path.exists(log111):
        with open(log111) as fh:
            starts = fh.read().split()
    if clean_exit(st) and got == "34567890;\n" and starts == ["0" * 16]:
        print("  PASS: a language server that exits at once is started once, with no signal blocked")
    else:
        print(f"  FAIL: ten edits, a server that exits at once: {desc(st)}, file {got!r}, starts {starts!r}")
        ok = False
    shutil.rmtree(d111)

    # Teardown order + SIGPIPE guard: stdout is a pipe whose reader is gone.
    # 1.10.1 died on its first write with the terminal still raw.
    rfd, wfd = os.pipe()
    os.close(rfd)
    p111 = "/tmp/cyim-deadpipe-smoke.txt"
    with open(p111, "wb") as fh:
        fh.write(b"x\n")
    pid, m = spawn111(p111, stdout_fd=wfd)
    os.close(wfd)
    time.sleep(0.5)
    wpid, st = os.waitpid(pid, os.WNOHANG)
    alive = (wpid == 0)
    attrs = None
    if alive:
        # Read the line discipline back through the master BEFORE closing it.
        try:
            os.write(m, b":q!\r")
        except OSError:
            pass
        t0 = time.time()
        st = None
        while time.time() - t0 < 3:
            wpid, s2 = os.waitpid(pid, os.WNOHANG)
            if wpid == pid:
                st = s2
                break
            time.sleep(0.05)
        if st is None:
            os.kill(pid, 9)
            os.waitpid(pid, 0)
    attrs = termios.tcgetattr(m)
    os.close(m)
    cooked = bool(attrs[3] & termios.ICANON) and bool(attrs[3] & termios.ECHO)
    if alive and clean_exit(st) and cooked:
        print("  PASS: stdout to a dead pipe — no SIGPIPE death, exit 0, terminal cooked")
    else:
        print(f"  FAIL: stdout to a dead pipe: {desc(st)}, terminal cooked = {cooked}")
        ok = False

    # A file with an attribute is saved in place (ADR 0006, condition 7), and the
    # kernel lets nobody write into a program that runs. So that save fails, and
    # nothing changes. Through 1.13.2 a new file without the attribute took the
    # program's name.
    p111 = "/tmp/cyim-busy-smoke"
    shutil.copy(CYIM, p111)
    with open(p111, "rb") as fh:
        program = fh.read()

    def save_busy():
        r = subprocess.run([CYIM, "--write", p111], input=b"new\n", capture_output=True)
        with open(p111, "rb") as fh:
            return r.returncode, fh.read()

    try:
        os.setxattr(p111, "user.cyim", b"1")
    except OSError:
        print("  SKIP: a running program with an attribute — /tmp has no user attributes")
    else:
        with subprocess.Popen([p111, "--headless", "/tmp/cyim-signal-smoke.txt"],
                              stdin=subprocess.PIPE, stdout=subprocess.DEVNULL) as busy:
            while_busy = save_busy()
            busy.stdin.close()
        after = save_busy()
        left = [n for n in os.listdir("/tmp") if n.startswith("cyim-busy-smoke.")]
        if while_busy == (1, program) and after == (0, b"new\n") \
                and os.getxattr(p111, "user.cyim") == b"1" and left == []:
            print("  PASS: a running program with an attribute: not saved, not touched; saved once it has ended")
        else:
            print(f"  FAIL: a running program with an attribute: exit {while_busy[0]}, untouched = "
                  f"{while_busy[1] == program}; ended: exit {after[0]}; left behind {left}")
            ok = False
    os.unlink(p111)

    # BUG-010: a signal from outside gives the terminal back, and cyim then ends
    # by that signal. Through 1.13.2 such a signal left the terminal raw, on the
    # alternate screen.
    print("=== v1.14.0 a signal from outside ===")
    import resource

    LEAVE = b"\x1b[?1049l\x1b[0m"

    def is_cooked(m):
        lflag = termios.tcgetattr(m)[3]
        return bool(lflag & termios.ICANON) and bool(lflag & termios.ECHO)

    def ended_by(st, sig):
        return st is not None and os.WIFSIGNALED(st) and os.WTERMSIG(st) == sig

    def until111(m, what, sec=5):
        """Collect output until `what` is in it, at most `sec` seconds. A busy
        machine takes its time, so what a case needs first is waited for."""
        out = b""
        t0 = time.time()
        while what not in out and time.time() - t0 < sec:
            out += drain111(m, 0.02)
        return out

    def signal111(m, pid, sig, read=True, to=None):
        """Send `sig` to `pid`, or to `to`, and wait for `pid`, at most 3 s,
        collecting what is still written (afterwards only, unless `read`).
        Returns (output, wait status or None if it had to be killed, cooked?)."""
        os.kill(pid if to is None else to, sig)
        out = b""
        st = None
        t0 = time.time()
        while st is None and time.time() - t0 < 3:
            if read:
                out += drain111(m, 0.1)
            else:
                time.sleep(0.1)
            wpid, s2 = os.waitpid(pid, os.WNOHANG)
            if wpid == pid:
                st = s2
        if st is None:
            os.kill(pid, 9)
            os.waitpid(pid, 0)
        cooked = is_cooked(m)
        out += drain111(m, 0.1)
        os.close(m)
        return out, st, cooked

    p111 = "/tmp/cyim-signal-smoke.txt"
    for sig in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
        with open(p111, "wb") as fh:
            fh.write(b"x\n")
        pid, m = spawn111(p111)
        until111(m, b"NORMAL")
        raw = not is_cooked(m)
        os.write(m, b"iunsaved")
        until111(m, b"unsaved")
        out, st, cooked = signal111(m, pid, sig)
        with open(p111, "rb") as fh:
            kept = fh.read() == b"x\n"
        if raw and cooked and out.endswith(LEAVE) and kept and ended_by(st, sig):
            print(f"  PASS: {sig.name} — terminal cooked, main screen back, ended by that signal")
        else:
            print(f"  FAIL: {sig.name}: {desc(st)}, terminal was raw = {raw}, is cooked = {cooked}, "
                  f"file kept = {kept}, last output {out[-40:]!r}")
            ok = False

    # `nohup cyim`: an ignored signal stays ignored, and the others still work.
    pid, m = spawn111(p111, child=lambda: signal.signal(signal.SIGHUP, signal.SIG_IGN))
    until111(m, b"NORMAL")
    os.kill(pid, signal.SIGHUP)
    drain111(m, 0.3)
    wpid, st = os.waitpid(pid, os.WNOHANG)
    if wpid == 0:
        _, st, cooked = signal111(m, pid, signal.SIGTERM)
        if cooked and ended_by(st, signal.SIGTERM):
            print("  PASS: an ignored SIGHUP stays ignored, and SIGTERM still ends it")
        else:
            print(f"  FAIL: SIGTERM with SIGHUP ignored: {desc(st)}, terminal cooked = {cooked}")
            ok = False
    else:
        os.close(m)
        print(f"  FAIL: an ignored SIGHUP ended the editor ({desc(st)})")
        ok = False

    # Room for descriptors up to 4: the SIGPIPE guard and the resize signalfd,
    # and none for the epoll set. Up to 3: only the guard, so the handler cannot
    # open /proc either. The editor runs without a resize watch, and a signal
    # does the same as ever.
    for last in (4, 3):
        def few_left():
            os.closerange(3, 256)
            resource.setrlimit(resource.RLIMIT_NOFILE, (last + 1, last + 1))

        pid, m = spawn111(p111, child=few_left)
        until111(m, b"NORMAL")
        os.write(m, b"i")
        out = until111(m, b"INSERT")
        _, st, cooked = signal111(m, pid, signal.SIGTERM)
        if b"INSERT" in out and cooked and ended_by(st, signal.SIGTERM):
            print(f"  PASS: descriptors only up to {last} — the editor runs, and SIGTERM ends it cooked")
        else:
            print(f"  FAIL: SIGTERM with descriptors up to {last}: {desc(st)}, terminal cooked = {cooked}")
            ok = False

    # Process 1 of a container is not ended by a signal it sends itself, so the
    # handler exits with the shell's number for it. (1.13.2 ran on: the kernel
    # drops a signal that process 1 has no handler for.)
    contained = ["unshare", "-Urpf", "--kill-child"]
    if shutil.which("unshare") and subprocess.run(contained + ["true"], capture_output=True).returncode == 0:
        pid, m = spawn111(p111, child=lambda: os.execvp("unshare", contained + [CYIM, p111]))
        until111(m, b"NORMAL")
        with open(f"/proc/{pid}/task/{pid}/children") as fh:
            inside = int(fh.read().split()[0])
        # `unshare` ends a moment after cyim, and hands its exit code on.
        out, st, cooked = signal111(m, pid, signal.SIGTERM, to=inside)
        if cooked and out.endswith(LEAVE) and st is not None and os.WIFEXITED(st) and os.WEXITSTATUS(st) == 143:
            print("  PASS: SIGTERM to cyim as process 1 of a container — terminal cooked, exit 143")
        else:
            print(f"  FAIL: SIGTERM to cyim as process 1: {desc(st)}, terminal cooked = {cooked}, output {out[-40:]!r}")
            ok = False
    else:
        print("  SKIP: no unprivileged namespaces here — cyim as process 1 of a container needs them")

    # The probe holds raw mode for 50 ms, and never leaves the main screen. On a
    # busy machine it can be done before the signal goes out: then once more.
    for _ in range(5):
        pid, m = spawn111("--probe")
        until111(m, b"raw mode active")
        more, st, cooked = signal111(m, pid, signal.SIGTERM)
        if not clean_exit(st):
            break
    if cooked and b"\x1b[?1049l" not in more and ended_by(st, signal.SIGTERM):
        print("  PASS: SIGTERM during --probe — terminal cooked, ended by that signal")
    else:
        print(f"  FAIL: SIGTERM during --probe: {desc(st)}, terminal cooked = {cooked}, output {more!r}")
        ok = False

    # A terminal that does not control cyim's session knows no background.
    pid, m = spawn111(p111, ctty=False)
    until111(m, b"NORMAL")
    raw = not is_cooked(m)
    out, st, cooked = signal111(m, pid, signal.SIGTERM)
    if raw and cooked and out.endswith(LEAVE) and ended_by(st, signal.SIGTERM):
        print("  PASS: SIGTERM on a terminal that is not the controlling one — cooked, main screen back")
    else:
        print(f"  FAIL: SIGTERM on a terminal that is not the controlling one: {desc(st)}, "
              f"terminal was raw = {raw}, is cooked = {cooked}, last output {out[-40:]!r}")
        ok = False

    # cyim is not always waiting for a key. Here its language server answers
    # `initialize` and never reads, and the file does not fit into the pipe, so
    # the first edit blocks cyim in the write.
    d111 = tempfile.mkdtemp(prefix="cyim-lsp-smoke-")
    with open(os.path.join(d111, "cyrius-lsp"), "w") as fh:
        fh.write("#!/bin/sh\n"
                 "printf 'Content-Length: 36\\r\\n\\r\\n{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{}}'\n"
                 "exec sleep 20\n")
    os.chmod(os.path.join(d111, "cyrius-lsp"), 0o755)
    p111 = os.path.join(d111, "big.cyr")
    with open(p111, "w") as fh:
        fh.write("var x = 1234567890;\n" * 10000)
    for how in ("SIGTERM", "a closed terminal"):
        pid, m = spawn111(p111, child=fake_first)
        until111(m, b"NORMAL")
        os.write(m, b"x")
        drain111(m, 1.0)
        os.write(m, b"ii")
        silent = drain111(m, 0.5) == b""       # blocked: no frame for the keys
        if how == "SIGTERM":
            out, st, cooked = signal111(m, pid, signal.SIGTERM)
            good = cooked and out.endswith(LEAVE) and ended_by(st, signal.SIGTERM)
        else:
            os.close(m)
            good, st, t0 = False, None, time.time()
            while st is None and time.time() - t0 < 3:
                time.sleep(0.05)
                wpid, s2 = os.waitpid(pid, os.WNOHANG)
                if wpid == pid:
                    st = s2
            if st is None:
                os.kill(pid, 9)
                os.waitpid(pid, 0)
            good = ended_by(st, signal.SIGHUP)
        if silent and good:
            print(f"  PASS: {how} ends cyim blocked in a write to its language server")
        else:
            print(f"  FAIL: {how} during a write to the language server: {desc(st)}, blocked = {silent}")
            ok = False
    shutil.rmtree(d111)

    # The same for a terminal that nobody reads. The way back to the main screen
    # does not fit there either, and cyim gives that up, not its end.
    p111 = "/tmp/cyim-signal-smoke.txt"
    with open(p111, "wb") as fh:
        fh.write((b"word " * 15 + b"\n") * 200)

    def unread111():
        """cyim, blocked in a write to a terminal that is full: keys make it draw
        until the terminal has had no room for 0.2 s."""
        pid, m = spawn111(p111)
        until111(m, b"NORMAL")
        sl = os.open(os.readlink(f"/proc/{pid}/fd/1"), os.O_RDWR | os.O_NOCTTY)
        full, t0 = 0, time.time()
        while full < 10 and time.time() - t0 < 10:
            try:
                os.write(m, b"jk")
            except BlockingIOError:
                pass
            time.sleep(0.02)
            full = 0 if select.select([], [sl], [], 0)[1] else full + 1
        os.close(sl)
        return pid, m

    pid, m = unread111()
    out, st, cooked = signal111(m, pid, signal.SIGTERM, read=False)
    if cooked and LEAVE not in out and ended_by(st, signal.SIGTERM):
        print("  PASS: SIGTERM ends cyim blocked in a write to a terminal that nobody reads")
    else:
        print(f"  FAIL: SIGTERM with a terminal that nobody reads: {desc(st)}, terminal cooked = {cooked}, "
              f"unread {len(out)} bytes, the way back among them = {LEAVE in out}")
        ok = False

    # A second signal while cyim gives the terminal back, as `timeout` sends one:
    # it must not cut that short, nor start it again. The full terminal holds cyim
    # at that place for half a second. When this script itself takes longer than
    # that to read, the way back is rightly missing, and the case runs again.
    for second in (signal.SIGTERM, signal.SIGHUP):
        for _ in range(5):
            pid, m = unread111()
            os.kill(pid, signal.SIGTERM)
            t0 = raw_at = time.time()
            while time.time() - t0 < 3:
                now = time.time()
                if is_cooked(m):
                    break
                raw_at = now
                time.sleep(0.005)
            os.kill(pid, second)
            time.sleep(0.05)
            late = time.time() - raw_at > 0.4
            out, st, cooked = signal111(m, pid, 0)
            if LEAVE in out or not late:
                break
        if cooked and out.endswith(LEAVE) and out.count(LEAVE) == 1 and ended_by(st, signal.SIGTERM):
            print(f"  PASS: SIGTERM, and {second.name} before cyim is done — main screen back, ended by the first")
        else:
            print(f"  FAIL: SIGTERM, and {second.name} before cyim is done: {desc(st)}, terminal cooked = {cooked}, "
                  f"the way back written {out.count(LEAVE)} times, last output {out[-40:]!r}")
            ok = False

    # In the background the terminal is somebody else's. `behind` is a shell in
    # small: it starts cyim in a group of its own, in the background or in front,
    # takes the terminal back from a stopped one, sets a mode of its own, and
    # sends what `kill %1` sends. With `few` cyim may only have the descriptors up
    # to 3, so it cannot read /proc and does not know that it is behind.
    def behind(front, few=False):
        m, sl = pty.openpty()
        rd, wr = os.pipe()
        shell = os.fork()
        if shell == 0:
            os.setsid()
            fcntl.ioctl(sl, termios.TIOCSCTTY, 0)
            signal.signal(signal.SIGTTOU, signal.SIG_IGN)
            pid = os.fork()
            if pid == 0:
                os.setpgid(0, 0)
                if front:
                    os.tcsetpgrp(sl, os.getpgrp())
                for i in (0, 1, 2):
                    os.dup2(sl, i)
                for s in (signal.SIGPIPE, signal.SIGHUP, signal.SIGINT, signal.SIGTERM, signal.SIGTTOU):
                    signal.signal(s, signal.SIG_DFL)
                os.closerange(3, 256)
                if few:
                    resource.setrlimit(resource.RLIMIT_NOFILE, (4, 4))
                os.execv(CYIM, [CYIM, p111])
            if front:
                t0 = time.time()               # raw mode: cyim is up
                while is_cooked(sl) and time.time() - t0 < 3:
                    time.sleep(0.02)
                time.sleep(0.3)
                os.kill(pid, signal.SIGSTOP)
            # In the background cyim stops by itself, when it asks for raw mode.
            _, st = os.waitpid(pid, os.WUNTRACED)
            first = os.WSTOPSIG(st) if os.WIFSTOPPED(st) else 0
            os.tcsetpgrp(sl, os.getpgrp())
            mode = termios.tcgetattr(sl)
            mode[3] = (mode[3] | termios.ICANON) & ~termios.ECHO
            termios.tcsetattr(sl, termios.TCSANOW, mode)
            mode = termios.tcgetattr(sl)
            time.sleep(0.2)                    # whatever cyim wrote is read by now
            os.write(wr, b"\0")
            os.kill(pid, signal.SIGTERM)
            os.kill(pid, signal.SIGCONT)
            wpid, t0 = 0, time.time()
            while wpid == 0 and time.time() - t0 < 3:
                wpid, st = os.waitpid(pid, os.WNOHANG | os.WUNTRACED)
                time.sleep(0.02)
            if wpid == 0:
                end = "still running"
            elif os.WIFSTOPPED(st):
                end = f"stopped by signal {os.WSTOPSIG(st)}"
            else:
                end = desc(st)
            if wpid == 0 or os.WIFSTOPPED(st):
                os.kill(pid, 9)
            kept = termios.tcgetattr(sl) == mode
            os.write(wr, repr((first, end, kept)).encode())
            os._exit(0)
        os.close(sl)
        os.close(wr)
        fcntl.fcntl(m, fcntl.F_SETFL, os.O_NONBLOCK)
        # The pty must be read all the time, or cyim blocks in its first frame.
        ans, after = b"", b""
        while True:
            ready, _, _ = select.select([rd, m], [], [], 10)
            if m in ready:
                try:
                    chunk = os.read(m, 65536)
                except OSError:
                    chunk = b""
                if ans:
                    after += chunk
            if rd in ready:
                chunk = os.read(rd, 4096)
                if not chunk:
                    break
                ans += chunk
            if not ready:
                os.kill(shell, 9)
                break
        os.waitpid(shell, 0)
        os.close(rd)
        os.close(m)
        return ans.lstrip(b"\0").decode(), after

    for front, stop, name in ((False, signal.SIGTTOU, "started in the background"),
                              (True, signal.SIGSTOP, "stopped, its terminal taken back")):
        got, after = behind(front)
        if got == repr((int(stop), "killed by signal 15", True)) and after == b"":
            print(f"  PASS: SIGTERM ends cyim {name}; the terminal is left alone")
        else:
            print(f"  FAIL: SIGTERM to cyim {name}: (stopped by, end, mode kept) = {got}, output {after!r}")
            ok = False
    # Then it does change the terminal's mode, and must not be stopped for that.
    got, _ = behind(True, few=True)
    if got == repr((int(signal.SIGSTOP), "killed by signal 15", False)):
        print("  PASS: SIGTERM ends cyim in the background without /proc")
    else:
        print(f"  FAIL: SIGTERM to cyim in the background without /proc: (stopped by, end, mode kept) = {got}")
        ok = False

    print("=== --replace-lines / --batch-lines against a model (300 random cases) ===")
    if line_verbs_model():
        print("  PASS: every edit matched the model; every invalid one was refused untouched")
    else:
        ok = False

    for p111 in ("/tmp/cyim-esc-\x1b]0;PWNED\x07-name.txt", "/tmp/cyim-c1-smoke.txt",
                 "/tmp/cyim-del-smoke.txt", "/tmp/cyim-esc-timeout-smoke.txt",
                 "/tmp/cyim-ss3-smoke.txt",
                 "/tmp/cyim-lsp-sigpipe-smoke.cyr", "/tmp/cyim-deadpipe-smoke.txt",
                 "/tmp/cyim-signal-smoke.txt"):
        try:
            os.unlink(p111)
        except OSError:
            pass

    print()
    if ok:
        print("integration smoke: all checks passed")
        return 0
    print("integration smoke: FAILURES present")
    return 1


if __name__ == "__main__":
    sys.exit(main())
