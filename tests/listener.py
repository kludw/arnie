"""Inject faults only in emitted C, leaving the real loopback transport in use."""
from pathlib import Path
import subprocess
import sys
import tempfile

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    source = Path('examples/network/server.arn')
    generated = subprocess.check_output([sys.argv[1], 'emit-c', source])
    (root / 'generated.c').write_bytes(generated)
    exe = root / 'probe'
    subprocess.run(['cc', '-std=c17', '-fsanitize=address,undefined',
                    '-fno-sanitize-recover=all', '-I', root, 'tests/listener.c',
                    '-o', exe], check=True)
    subprocess.run([exe], check=True, timeout=10)
