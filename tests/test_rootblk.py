"""tools/rootblk.c (host build): XXH64 against xxhsum, and that a payload is all or nothing."""
import os
import pathlib
import shutil
import struct
import subprocess
import tempfile
import unittest

SRC = pathlib.Path(__file__).resolve().parents[1] / 'tools/rootblk.c'
MIB = 1 << 20


class RootBlk(unittest.TestCase):
    def setUp(self):
        self.d = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.d)
        self.exe = self.d / 'rootblk'
        subprocess.run(['clang', '-O1', '-DHOST', '-fsanitize=address,undefined', '-fno-sanitize-recover=all',
                        SRC, '-o', self.exe], check=True)
        self.old = [os.urandom(MIB) for _ in range(5)]
        self.dev = self.d / 'dev'
        self.dev.write_bytes(b''.join(self.old))

    def call(self, *args):
        return subprocess.run([self.exe, *map(str, args)], capture_output=True)

    def sums(self):
        return [int(x, 16) for x in self.call('sum', self.dev, 5).stdout.split()]

    @unittest.skipUnless(shutil.which('xxhsum'), 'no xxhsum')
    def test_sum_is_xxh64(self):
        for block, ours in zip(self.old, self.sums()):
            out = subprocess.run(['xxhsum', '-H1'], input=block, capture_output=True).stdout
            self.assertEqual(int(out.split()[0], 16), ours)

    def payload(self, change):
        s, p = self.sums(), self.d / 'p'
        keep = self.dev.read_bytes()
        self.dev.write_bytes(b''.join(change.get(i, b) for i, b in enumerate(self.old)))
        after = self.sums()
        self.dev.write_bytes(keep)
        p.write_bytes(b''.join(struct.pack('<QQQ', i, s[i], after[i]) + b for i, b in change.items()))
        return p

    def test_get(self):
        self.assertEqual(self.call('get', self.dev, 3, 1).stdout, self.old[3] + self.old[1])

    def test_write(self):
        new = {1: os.urandom(MIB), 4: os.urandom(MIB)}
        p = self.payload(new)
        before = self.dev.read_bytes()
        self.assertEqual(self.call('check', self.dev, p).returncode, 0)
        self.assertEqual(self.dev.read_bytes(), before)
        self.assertEqual(self.call('write', self.dev, p).returncode, 0)
        self.assertEqual(self.dev.read_bytes(), b''.join(new.get(i, b) for i, b in enumerate(self.old)))

    def test_refuses_without_writing(self):
        p = self.payload({0: os.urandom(MIB), 4: os.urandom(MIB)})
        good = p.read_bytes()
        cases = {'damaged': good[:-1] + bytes([good[-1] ^ 1]), 'truncated': good[:-5]}
        for name, data in cases.items():
            with self.subTest(name):
                p.write_bytes(data)
                before = self.dev.read_bytes()
                self.assertNotEqual(self.call('write', self.dev, p).returncode, 0)
                self.assertEqual(self.dev.read_bytes(), before)
        p.write_bytes(good)     # the device changed in the last block: the first must stay too
        with self.dev.open('r+b') as f:
            f.seek(4 * MIB + 7)
            f.write(b'changed')
        before = self.dev.read_bytes()
        self.assertNotEqual(self.call('write', self.dev, p).returncode, 0)
        self.assertEqual(self.dev.read_bytes(), before)


if __name__ == '__main__':
    unittest.main()
