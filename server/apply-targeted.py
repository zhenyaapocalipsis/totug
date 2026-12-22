"""Apply the existing signed updater delta on VPS, reusing its current pack."""
import hashlib
import json
import os
import struct
import sys

base_path, patch_path, target_path = sys.argv[1:]
def digest(filename):
    with open(filename, 'rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()

with open(patch_path, 'rb') as patch:
    if patch.read(8) != b'TYRDELTA':
        raise ValueError('Wrong patch format')
    length = struct.unpack('<I', patch.read(4))[0]
    if length > 16 * 1024 * 1024:
        raise ValueError('Unbounded patch header')
    header = json.loads(patch.read(length))
    payload = patch.tell()
    if header['format'] != 1 or digest(base_path) != header['from_sha']:
        raise ValueError('Base pack mismatch')
    base_size = os.path.getsize(base_path)
    patch_size = os.path.getsize(patch_path)
    written = 0
    with open(base_path, 'rb') as base, open(target_path, 'xb') as target:
        for kind, offset, size in header['ops']:
            if kind not in (0, 1) or offset < 0 or size <= 0 or written + size > header['target_size']:
                raise ValueError('Invalid copy operation')
            source = base if kind == 0 else patch
            start = offset if kind == 0 else payload + offset
            if start + size > (base_size if kind == 0 else patch_size):
                raise ValueError('Copy exceeds source')
            source.seek(start)
            remaining = size
            while remaining:
                data = source.read(min(remaining, 1024 * 1024))
                if not data:
                    raise ValueError('Truncated patch')
                target.write(data)
                remaining -= len(data)
            written += size
        target.flush()
        os.fsync(target.fileno())
    if written != header['target_size'] or digest(target_path) != header['target_sha']:
        raise ValueError('Reconstructed target hash mismatch')
    print('TARGETED RECONSTRUCTION PASSED', header['build'], written)
