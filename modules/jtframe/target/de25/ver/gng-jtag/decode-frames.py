# SPDX-License-Identifier: GPL-3.0-or-later
from pathlib import Path
import hashlib
import json
import struct
import sys

from PIL import Image

records = []
for filename in sys.argv[1:]:
    path = Path(filename)
    data = path.read_bytes()
    if len(data) < 16:
        continue
    kind, fmt, offset, attrs, width, height, stride, out_w, out_h = struct.unpack(
        '>BB7H', data[:16]
    )
    record = dict(file=path.name, type=kind, format=fmt, offset=offset,
                  attrs=attrs, width=width, height=height, stride=stride,
                  output_width=out_w, output_height=out_h,
                  sha256=hashlib.sha256(data).hexdigest())
    if (kind == 1 and offset == 256 and 0 < width <= 1024
            and 0 < height <= 1024 and len(data) >= offset + stride * height):
        pixels = data[offset:offset + stride * height]
        if fmt == 1:
            frame = Image.frombytes('RGB', (width, height), pixels, 'raw', 'RGB', stride)
        elif fmt == 2:
            frame = Image.frombytes('RGB', (width, height), pixels, 'raw', 'RGBX', stride)
        elif fmt == 0:
            rgb = bytearray()
            for y in range(height):
                for x in range(width):
                    value = int.from_bytes(pixels[y * stride + 2*x:y * stride + 2*x + 2], 'big')
                    rgb.extend(((value >> 11) * 255 // 31,
                                ((value >> 5) & 63) * 255 // 63,
                                (value & 31) * 255 // 31))
            frame = Image.frombytes('RGB', (width, height), bytes(rgb))
        else:
            raise ValueError(f'Unknown pixel format {fmt}')
        output = path.with_suffix('.png')
        frame.save(output)
        record['image'] = output.name
        record['pixel_sha256'] = hashlib.sha256(frame.tobytes()).hexdigest()
        record['unique_colors'] = len(frame.getcolors(width * height))
    records.append(record)
print(json.dumps(records, indent=2))
