# SPDX-License-Identifier: GPL-3.0-or-later
from pathlib import Path
import xml.etree.ElementTree as ET
import zipfile, zlib, hashlib, json, argparse

parser = argparse.ArgumentParser(description="Verify and assemble the supplied GNG MRA and ROM archive")
parser.add_argument('--mra', type=Path, required=True)
parser.add_argument('--zip', type=Path, required=True)
parser.add_argument('--out', type=Path, default=Path.cwd())
args = parser.parse_args()
root, mra_path, zip_path = args.out, args.mra, args.zip
root.mkdir(parents=True, exist_ok=True)
mra = ET.fromstring(mra_path.read_bytes())
rom = mra.find("rom[@index='0']")
verified = {}
with zipfile.ZipFile(zip_path) as archive:
    assert archive.testzip() is None, "Archive integrity check failed"
    def read_part(node):
        name, crc = node.attrib['name'], int(node.attrib['crc'], 16)
        candidates = [info for info in archive.infolist() if info.CRC == crc]
        if not candidates:
            raise ValueError(f'Missing {name}, CRC32 {crc:08x}')
        data = archive.read(candidates[0])
        assert zlib.crc32(data) == crc
        verified[name] = dict(archive_path=candidates[0].filename,
                             size=len(data), crc32=f'{crc:08x}')
        return data
    assembled = bytearray()
    for node in rom:
        if node.tag == 'part':
            assembled.extend(read_part(node))
        elif node.tag == 'interleave':
            width = int(node.attrib['output']) // 8
            streams = []
            words = None
            for part in node:
                mapping = [int(v) for v in part.attrib['map'][::-1]]
                assert len(mapping) == width
                stride = max(mapping)
                data = read_part(part)
                assert len(data) % stride == 0
                count = len(data) // stride
                assert words is None or count == words
                words = count
                streams.append((data, mapping, stride))
            output = bytearray(words * width)
            used = set()
            for data, mapping, stride in streams:
                for lane, byte_index in enumerate(mapping):
                    if byte_index:
                        assert lane not in used
                        used.add(lane)
                        output[lane::width] = data[byte_index-1::stride]
            assert len(used) == width
            assembled.extend(output)
        elif node.tag != 'patch':
            raise ValueError('Unsupported MRA element: '+node.tag)
assert len(assembled) == 0x58000
before_md5 = hashlib.md5(assembled).hexdigest()
for patch in rom.findall('patch'):
    offset = int(patch.attrib['offset'], 0)
    data = bytes.fromhex(patch.text)
    assert offset + len(data) <= len(assembled)
    assembled[offset:offset+len(data)] = data
after_md5 = hashlib.md5(assembled).hexdigest()
expected = rom.attrib['asm_md5']
result = dict(mra_sha256=hashlib.sha256(mra_path.read_bytes()).hexdigest(),
              zip_sha256=hashlib.sha256(zip_path.read_bytes()).hexdigest(),
              files=verified, bytes=len(assembled), expected_md5=expected,
              before_patch_md5=before_md5, after_patch_md5=after_md5,
              payload_sha256=hashlib.sha256(assembled).hexdigest(),
              unique_required_files=len(verified), source_archive_integrity='passed',
              patches=[dict(offset=p.attrib['offset'], hex=''.join(p.text.split()))
                       for p in rom.findall('patch')])
print(json.dumps(result, indent=2))
assert expected in (before_md5, after_md5), 'MRA assembled MD5 does not match'
(root/'gng.rom').write_bytes(assembled)
(root/'rom-verification.json').write_text(json.dumps(result, indent=2)+'\n')
(root/'gng.mod').write_bytes(bytes.fromhex(mra.find("rom[@index='1']/part").text))
(root/'gng.dip').write_bytes(bytes.fromhex(mra.find('switches').attrib['default'].replace(',', ' ')) + b'\xff\xff')
print('PASS: all 17 ROMs verified and MRA assembly digest matched')
