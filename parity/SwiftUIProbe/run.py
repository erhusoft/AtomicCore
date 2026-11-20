"""Runs the fixed SwiftUI animation oracle and stores its output under out/.

Usage: python3 -I run.py
Compiles oracle.swift for macOS arm64 with the Xcode SDK, runs it twice, and checks that both runs print the same
lines. Exits non-zero if the runs differ or a command fails.
"""
import pathlib
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE / "out"
BINARY = OUT / "oracle-binary"
DEVELOPER_DIR = "/Applications/Xcode.app/Contents/Developer"


def run(command, **kwargs):
    return subprocess.run(command, check=True, text=True, capture_output=True, **kwargs)


TIME_TOLERANCE = 0.02
# Restart speed peaks near 300 units/s. A sample may move by up to MAX_SPEED * TIME_TOLERANCE because of timing jitter,
# so the allowed value difference is VALUE_TOLERANCE plus that displacement.
VALUE_TOLERANCE = 5.0
MAX_SPEED = 300.0


def parse(line):
    header, _, body = line.rpartition("|")
    samples = [tuple(map(float, item.split(","))) for item in body.split()]
    return header, samples


def compare(first_lines, second_lines):
    problems = []
    if len(first_lines) != len(second_lines):
        return ["different number of scenario lines"]
    for index, (a, b) in enumerate(zip(first_lines, second_lines)):
        header_a, samples_a = parse(a)
        header_b, samples_b = parse(b)
        if header_a != header_b:
            problems.append(f"line {index}: headers differ")
            continue
        for ta, va in samples_a:
            nearest = min(samples_b, key=lambda s: abs(s[0] - ta), default=None)
            if nearest is None or abs(nearest[0] - ta) > TIME_TOLERANCE or abs(nearest[1] - va) > VALUE_TOLERANCE + MAX_SPEED * TIME_TOLERANCE:
                problems.append(f"line {index}: sample at t={ta} differs beyond tolerance ({va} vs {nearest})")
                break
    return problems


def main():
    OUT.mkdir(exist_ok=True)
    env = {"DEVELOPER_DIR": DEVELOPER_DIR, "PATH": "/usr/bin:/bin"}
    sdk = run(["xcrun", "--sdk", "macosx", "--show-sdk-path"], env=env).stdout.strip()
    compile_log = run([
        "xcrun", "swiftc", "-sdk", sdk, "-target", "arm64-apple-macos15.0",
        str(HERE / "oracle.swift"), "-o", str(BINARY),
    ], env=env)
    (OUT / "compile.txt").write_text(compile_log.stdout + compile_log.stderr)

    first = run([str(BINARY)])
    second = run([str(BINARY)])
    (OUT / "oracle-run-1.txt").write_text(first.stdout)
    (OUT / "oracle-run-2.txt").write_text(second.stdout)
    problems = compare(first.stdout.splitlines(), second.stdout.splitlines())
    if problems:
        for problem in problems:
            print("FAIL: " + problem)
        return 1
    print(f"PASS: {len(first.stdout.splitlines())} scenario lines match within tolerance; output in {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
