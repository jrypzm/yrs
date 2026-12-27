#!/usr/bin/env python3
"""Makes the test songs: the same 35 as the Android screenshots, silent but as long as they say, with their covers.
songs.py <folder> <covers folder>"""
import os, struct, sys, math
out, covers = sys.argv[1], sys.argv[2]
ALBUMS = [
    ("Slow Weather", "Mara Vell", "fog", ["Lantern Hours", "Porch Light", "Slow Weather", "The Long Way", "Paper Moons", "Northbound", "Glass Harbour", "Undertow", "Small Hours", "Kept", "Afterglow"]),
    ("Bloom", "Juno Park", "bloom", ["Open Window", "Petals", "Sunday Again", "Bloom"]),
    ("Concrete Gardens", "The Low Hours", "concrete", ["Grey Rooms", "Overpass", "Weeds"]),
    ("Dunes", "Sol Arden", "dunes", ["Heat Lines", "Mirage", "Caravan"]),
    ("Embers", "Kite & Coast", "ember", ["Kindling", "Slow Burn", "Ash Road"]),
    ("Fern Hollow", "Ada Lowe", "fern", ["Underleaf", "Rain on Moss"]),
    ("Night Swim", "Oceanic", "ocean", ["Tidepool", "Night Swim", "Salt"]),
    ("Moonrise", "Mara Vell", "moon", ["Moonrise", "Silver"]),
    ("Snowfield", "Halden", "snow", ["White Out", "Breath"]),
    ("Haze", "Lumen Drift", "haze", ["Haze", "Soft Focus"]),
]
def table(poly, bits):
    t = []
    for i in range(256):
        c = i << (bits - 8)
        for _ in range(8): c = (c << 1 ^ poly if c >> (bits - 1) & 1 else c << 1) & (1 << bits) - 1
        t.append(c)
    return t
T8, T16 = table(0x07, 8), table(0x8005, 16)
def crc8(d):
    c = 0
    for b in d: c = T8[c ^ b]
    return c
def crc16(d):
    c = 0
    for b in d: c = (c << 8 & 0xFFFF) ^ T16[c >> 8 ^ b]
    return c
def num(n):
    if n < 0x80: return bytes([n])
    if n < 0x800: return bytes([0xC0 | n >> 6, 0x80 | n & 63])
    return bytes([0xE0 | n >> 12, 0x80 | n >> 6 & 63, 0x80 | n & 63])
def flac(path, secs, tags, jpg):
    frames = round(secs * 44100 / 4096); n = frames * 4096
    info = struct.pack(">HH", 4096, 4096) + bytes(6) + struct.pack(">Q", 44100 << 44 | 1 << 41 | 15 << 36 | n) + bytes(16)
    v = [f"{k}={x}".encode() for k, x in tags.items()]
    com = struct.pack("<I", 5) + b"pearl" + struct.pack("<I", len(v)) + b"".join(struct.pack("<I", len(x)) + x for x in v)
    pic = struct.pack(">II", 3, 10) + b"image/jpeg" + struct.pack(">IIIIII", 0, 0, 0, 0, 0, len(jpg)) + jpg
    block = lambda kind, d: bytes([kind]) + len(d).to_bytes(3, "big") + d
    with open(path, "wb") as f:
        f.write(b"fLaC" + block(0, info) + block(4, com) + block(0x80 | 6, pic))
        for i in range(frames):
            h = b"\xff\xf8\xc9\x18" + num(i); h += bytes([crc8(h)]); h += bytes(6)
            f.write(h + struct.pack(">H", crc16(h)))
i = 0
for album, artist, cover, titles in ALBUMS:
    os.makedirs(f"{out}/{album}", exist_ok=True)
    jpg = open(f"{covers}/{cover}.jpg", "rb").read()
    for k, t in enumerate(titles):
        i += 1
        flac(f"{out}/{album}/{k + 1} {t}.flac", (150000 + i * 37000 % 170000) / 1000, dict(TITLE=t, ARTIST=artist, ALBUM=album, DATE="2024", TRACKNUMBER=k + 1), jpg)
os.makedirs(f"{out}/Short", exist_ok=True)
for k, t in enumerate(["one", "two", "three"]):
    n = int(44100 * 2.0)
    d = b"".join(struct.pack("<h", int(3000 * math.sin(6.283 * (220 * (k + 2)) * x / 44100))) for x in range(n))
    open(f"{out}/Short/{t}.wav", "wb").write(b"RIFF" + struct.pack("<I", 36 + len(d)) + b"WAVEfmt " + struct.pack("<IHHIIHH", 16, 1, 1, 44100, 88200, 2, 16) + b"data" + struct.pack("<I", len(d)) + d)
open(f"{out}/Broken.mp3", "w").write("not a song")
