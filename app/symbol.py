"""Malt ein einfaches Platzhalter-Symbol (1024 x 1024, ohne Transparenz) für die Probe-App. Braucht nichts außer Python."""
import struct
import sys
import zlib

N = 1024
rows = bytearray()
for y in range(N):
    rows.append(0)
    for x in range(N):
        dx, dy = x - N / 2, y - N * 0.46
        inside = dx * dx + dy * dy < (N * 0.30) ** 2
        leaf = (x - N * 0.56) ** 2 + (y - N * 0.2) ** 2 < (N * 0.09) ** 2
        if leaf:
            rows += bytes((46, 125, 91))
        elif inside:
            rows += bytes((208, 60, 50))
        else:
            rows += bytes((28, 22 + y * 30 // N, 70 + y * 40 // N))


def chunk(kind: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)


png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b"")
with open(sys.argv[1], "wb") as f:
    f.write(png)
