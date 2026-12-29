from struct import pack
from PIL import Image

SIZES = (24, 32, 48, 64, 96)
# Windows scheme order, including alternate select, link, pin and person.
ROLES = (
    "default help progress wait crosshair text pencil not-allowed "
    "ns-resize ew-resize nwse-resize nesw-resize move n-resize pointer "
    "default pointer"
).split()


def cur(frame, hot):
    entries = bytearray(pack("<HHH", 0, 2, len(SIZES)))
    data = bytearray()
    for n in SIZES:
        image = frame.resize((n, n), Image.Resampling.LANCZOS).transpose(
            Image.Transpose.FLIP_TOP_BOTTOM
        )
        # CUR stores a bottom-up color bitmap followed by a 1-bit AND mask.
        # Both count toward the DIB height. Mask rows are DWORD-aligned.
        stride = (n + 31) // 32 * 4
        mask = bytearray(stride * n)
        for i, alpha in enumerate(image.getchannel("A").tobytes()):
            if not alpha:
                y, x = divmod(i, n)
                mask[y * stride + x // 8] |= 128 >> (x % 8)
        dib = pack("<IiiHH6I", 40, n, 2 * n, 1, 32, 0, 4 * n * n, 0, 0, 0, 0)
        dib += image.tobytes("raw", "BGRA") + mask
        x, y = (min(n - 1, round(v * n / 24)) for v in hot)
        entries.extend(pack("<4BHHII", n, n, 0, 0, x, y, len(dib), 6 + 16 * len(SIZES) + len(data)))
        data.extend(dib)
    return bytes(entries + data)


# RIFF chunks start on even boundaries. Padding is outside the payload length.
def chunk(tag, payload):
    return tag + pack("<I", len(payload)) + payload + bytes(len(payload) % 2)


def ani(frames, ticks=1):
    count = len(frames)
    # ANI uses whole 1/60 s ticks. 48 frames take 800 ms.
    head = pack("<9I", 36, count, count, 0, 0, 0, 0, ticks, 1)
    icons = b"".join(chunk(b"icon", f) for f in frames)
    return chunk(b"RIFF", b"ACON" + chunk(b"anih", head) + chunk(b"LIST", b"fram" + icons))
