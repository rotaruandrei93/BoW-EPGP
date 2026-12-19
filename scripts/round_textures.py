import struct, math, sys
out = sys.argv[1]
def tga(path, w, h, px):  # px[y][x] = alpha 0..255, top row first; white RGB
    hdr = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x28)
    with open(path, 'wb') as f:
        f.write(hdr)
        for y in range(h):
            for x in range(w):
                f.write(bytes((255, 255, 255, px[y][x])))
SS = 6
def cover(test, x, y):
    n = 0
    for i in range(SS):
        for j in range(SS):
            if test(x + (i + 0.5) / SS, y + (j + 0.5) / SS): n += 1
    return round(255 * n / (SS * SS))
N = 16
# the fill: left, right, top, bottom (solid), then the corners TL TR BL BR (quarter discs)
centers = [(N, N), (0, N), (N, 0), (0, 0)]
px = [[0] * (8 * N) for _ in range(N)]
for p in range(4):
    for y in range(N):
        for x in range(N): px[y][p * N + x] = 255
for k, (cx, cy) in enumerate(centers):
    for y in range(N):
        for x in range(N):
            px[y][(4 + k) * N + x] = cover(lambda u, v: math.hypot(u - cx, v - cy) <= N, x, y)
tga(out + '/roundfill.tga', 8 * N, N, px)
# the outline's corner (top left): a quarter ring, 1/6 of the corner thick (the corner is 6 screen pixels: the ring is one)
T = N / 6.0
px = [[cover(lambda u, v: N - T <= math.hypot(u - N, v - N) <= N, x, y) for x in range(N)] for y in range(N)]
tga(out + '/roundring.tga', N, N, px)
