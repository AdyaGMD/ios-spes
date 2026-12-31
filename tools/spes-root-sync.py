#!/usr/bin/env python3
"""Keep a local copy of the phone's iOS root current, and install changes to it, in about a minute.

  spes-root-sync.py pull LOCAL.img            fetch only the 1 MiB blocks that differ from the phone
  spes-root-sync.py install OLD.img NEW.img DIR [--write]
                                              payload + rollback in DIR; checks the phone against OLD and,
                                              with --write, writes NEW's blocks and reads them back
  spes-root-sync.py rollback DIR [--write]    put OLD's blocks back

The phone must be in OrangeFox (adb "recovery"), userdata not mounted. Only userdata is ever written, and
only blocks whose content is exactly OLD's. tools/rootblk.c is the phone's side.
"""
import os
import struct
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BIN = ROOT / 'research/rootblk'
MIB, COUNT = 1 << 20, 16384
DEV, REMOTE = '/dev/block/by-name/userdata', '/tmp/rootblk'
ADB = os.environ.get('ADB', str(Path.home() / 'Library/Android/sdk/platform-tools/adb'))


def adb(*args, **kw):
    return subprocess.run([ADB, *args], check=True, capture_output=True, **kw).stdout


def build():
    BIN.mkdir(parents=True, exist_ok=True)
    src = str(ROOT / 'tools/rootblk.c')
    subprocess.run(['/opt/homebrew/opt/llvm/bin/clang', '--target=aarch64-linux-gnu', '-O2', '-ffreestanding',
                    '-fno-builtin', '-nostdlib', '-static', '-fuse-ld=lld', src, '-o', BIN / 'rootblk.arm64'], check=True)
    subprocess.run(['clang', '-O2', '-DHOST', src, '-o', BIN / 'rootblk.host'], check=True)


def phone():
    if adb('get-state').strip() != b'recovery' or adb('shell', 'getprop ro.product.device').strip() != b'spes':
        sys.exit('the phone is not spes in recovery')
    if adb('shell', f'readlink -f {DEV}').strip() != b'/dev/block/sda16':
        sys.exit('unexpected userdata mapping')
    for line in adb('shell', 'cat /proc/mounts').decode().splitlines():
        if line.split()[0] in (DEV, '/dev/block/sda16'):
            sys.exit('userdata is mounted')
    adb('push', str(BIN / 'rootblk.arm64'), REMOTE)
    adb('shell', f'chmod 755 {REMOTE}')


def sized(p):
    if p.stat().st_size != MIB * COUNT:
        sys.exit(f'{p} is not 16 GiB')


def local_sums(p):
    return subprocess.run([BIN / 'rootblk.host', 'sum', p, str(COUNT)], check=True, capture_output=True).stdout.split()


def phone_sums():
    got = adb('exec-out', f'{REMOTE} sum {DEV} {COUNT}').split()
    if len(got) != COUNT:
        sys.exit(f'the phone summed {len(got)} blocks of {COUNT}')
    return got


def both(p):
    with ThreadPoolExecutor() as pool:
        a, b = pool.submit(local_sums, p), pool.submit(phone_sums)
        return a.result(), b.result()


def pull(p):
    sized(p)
    phone()
    ours, theirs = both(p)
    differ = [i for i in range(COUNT) if ours[i] != theirs[i]]
    print(f'{len(differ)} of {COUNT} MiB differ', flush=True)
    with p.open('r+b') as f:
        for k in range(0, len(differ), 200):
            part = differ[k:k + 200]
            data = adb('exec-out', f'{REMOTE} get {DEV} ' + ' '.join(map(str, part)))
            if len(data) != MIB * len(part):
                sys.exit('short read from the phone')
            for i, n in enumerate(part):
                f.seek(n * MIB)
                f.write(data[i * MIB:(i + 1) * MIB])
    if differ and local_sums(p) != theirs:
        sys.exit('the copy does not match the phone')
    p.with_suffix('.sums').write_bytes(b'\n'.join(theirs))     # install() need not read OLD again
    print(f'{p} now matches the phone (all {COUNT} blocks)')


def send(payload, write):
    phone()
    adb('push', str(payload), '/tmp/rootblk.payload')
    try:
        for step in ('check', 'write') if write else ('check',):
            r = subprocess.run([ADB, 'shell', f'{REMOTE} {step} {DEV} /tmp/rootblk.payload; echo status $?'],
                               capture_output=True, text=True)
            if 'status 0' not in r.stdout.split('\n'):
                sys.exit(f'{step} failed: {r.stdout}{r.stderr}')
    finally:
        adb('shell', 'rm -f /tmp/rootblk.payload')
    print('written, flushed and read back' if write else 'the phone matches; nothing written (--write writes)')


def install(old, new, d, write):
    sized(old)
    sized(new)
    kept = old.with_suffix('.sums')
    fresh = kept.is_file() and kept.stat().st_mtime >= old.stat().st_mtime
    with ThreadPoolExecutor() as pool:
        a, b = pool.map(lambda p: kept.read_bytes().split() if p == old and fresh else local_sums(p), (old, new))
    differ = [i for i in range(COUNT) if a[i] != b[i]]
    d.mkdir(parents=True)
    with old.open('rb') as o, new.open('rb') as n, (d / 'forward').open('wb') as fw, (d / 'rollback').open('wb') as rb:
        for i in differ:
            for f, out, x, y in ((n, fw, a, b), (o, rb, b, a)):
                f.seek(i * MIB)
                out.write(struct.pack('<QQQ', i, int(x[i], 16), int(y[i], 16)) + f.read(MIB))
    print(f'{len(differ)} MiB change; payload and rollback in {d}', flush=True)
    send(d / 'forward', write)


def main():
    args = [a for a in sys.argv[1:] if a != '--write']
    write = '--write' in sys.argv
    build()
    if len(args) == 2 and args[0] == 'pull':
        pull(Path(args[1]))
    elif len(args) == 4 and args[0] == 'install':
        install(Path(args[1]), Path(args[2]), Path(args[3]), write)
    elif len(args) == 2 and args[0] == 'rollback':
        send(Path(args[1]) / 'rollback', write)
    else:
        sys.exit(__doc__)


if __name__ == '__main__':
    main()
