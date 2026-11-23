#!/usr/bin/env python3
"""Builds the mkxp-z PS4 test game (RGSS3) from main.rb into <out-dir>:
Game.ini, Data/Scripts.rvdata2 (Ruby Marshal 4.8 of [[id, name, zlib(code)]]), Audio/SE/beep.wav,
Audio/BGM/tune.wav. No RTP needed; text uses mkxp-z's built-in fallback font.
usage: make-testgame.py <out-dir>"""
import math, os, struct, sys, wave, zlib

HERE = os.path.dirname(os.path.abspath(__file__))


def m_long(n):  # Ruby Marshal w_long
    if n == 0:
        return b"\x00"
    if 0 < n < 123:
        return bytes([n + 5])
    if -124 < n < 0:
        return bytes([(n - 5) & 0xFF])
    out = b""
    for i in range(1, 5):
        out += bytes([n & 0xFF])
        n >>= 8
        if n == 0 or n == -1:
            return bytes([i if n == 0 else 256 - i]) + out
    raise ValueError("too big")


def m_str(b):  # raw (binary) String: '"' len bytes
    return b'"' + m_long(len(b)) + b


def scripts_rvdata2(scripts):
    out = b"\x04\x08[" + m_long(len(scripts))
    for i, (name, code) in enumerate(scripts):
        out += b"[" + m_long(3) + b"i" + m_long(1000 + i) + m_str(name.encode()) + m_str(zlib.compress(code.encode()))
    return out


def write_wav(path, samples, rate=44100):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 20000)) for s in samples))


def tone(freq, secs, rate=44100, fade=0.01):
    n = int(secs * rate)
    f = int(fade * rate)
    return [math.sin(2 * math.pi * freq * i / rate) * min(1, i / f, (n - i) / f) for i in range(n)]


def main():
    out = sys.argv[1]
    os.makedirs(os.path.join(out, "Data"), exist_ok=True)
    with open(os.path.join(out, "Game.ini"), "w", newline="\r\n") as f:
        f.write("[Game]\nRTP=\nLibrary=System\\RGSS301.dll\nScripts=Data\\Scripts.rvdata2\nTitle=mkxp-z PS4 test\n")
    code = open(os.path.join(HERE, "main.rb"), encoding="utf-8").read()
    with open(os.path.join(out, "Data", "Scripts.rvdata2"), "wb") as f:
        f.write(scripts_rvdata2([("Main", code)]))
    write_wav(os.path.join(out, "Audio", "SE", "beep.wav"), tone(880, 0.15))
    notes = [262, 330, 392, 523, 392, 330]  # C E G C' G E, 0.25 s each
    write_wav(os.path.join(out, "Audio", "BGM", "tune.wav"), sum((tone(n, 0.25) for n in notes), []))
    print("test game written to", out)


main()
