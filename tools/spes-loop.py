#!/usr/bin/env python3
"""Unattended test boots for spes: boot an image, wait for it to reset into Fastboot, read its log.

  spes-loop.py run IMAGE [IMAGE ...]   each image once, in order; prints a comparison
  spes-loop.py report LOG [LOG ...]    the comparison alone, from saved logs
  spes-loop.py status                  what the phone is doing now

Images need a kernel with patch 0171 and spesauto=SECS on their command line (without it the phone has
to be put into Fastboot by hand). Only `fastboot boot` and `adb reboot bootloader` are used and the log
is only read: nothing is flashed. The phone must identify as spes. Logs: research/loop/.
"""
import os, re, statistics, subprocess, sys, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RECOVERY = Path(os.environ.get('SPES_RECOVERY', ROOT / 'recovery/orangefox-spes-miui.img'))
OUT = ROOT / 'research/loop'
TOOLS = Path.home() / 'Library/Android/sdk/platform-tools'
os.environ['PATH'] += f':{TOOLS}'


def sh(*cmd, timeout=60):
    try:
        r = subprocess.run([str(c) for c in cmd], capture_output=True, text=True, timeout=timeout)
        return r.returncode, r.stdout + r.stderr
    except subprocess.TimeoutExpired:
        return 124, 'timed out'


def state():
    if sh('fastboot', 'devices')[1].strip():
        return 'fastboot'
    for line in sh('adb', 'devices')[1].splitlines()[1:]:
        if '\t' in line and not line.startswith('emulator-'):
            return line.split('\t')[1].strip()      # device, recovery, unauthorized, ...
    return 'absent'


def wait(want, secs, what):
    end = time.time() + secs
    while time.time() < end:
        if state() in want:
            return True
        time.sleep(1)
    print(f'!! {what}: not seen in {secs} s (phone is "{state()}")', flush=True)
    return False


def to_fastboot():
    s = state()
    if s in ('device', 'recovery'):
        sh('adb', 'reboot', 'bootloader')
    elif s != 'fastboot':
        sys.exit(f'phone is "{s}": put it into Fastboot by hand once (hold Power + Volume down)')
    if not wait(('fastboot',), 60, 'Fastboot'):
        sys.exit(1)
    if 'product: spes' not in sh('fastboot', 'getvar', 'product')[1]:
        sys.exit('refusing: the Fastboot device is not spes, or its Fastboot hangs')


def boot(image):
    rc, out = sh('fastboot', 'boot', image, timeout=120)
    if rc:
        sys.exit(f'fastboot boot {image} failed:\n{out}')


def auto_secs(image):
    m = re.search(rb'spesauto=(\d+)', image.read_bytes())
    return int(m.group(1)) if m else None


def run(image):
    secs = auto_secs(image)
    to_fastboot()
    print(f'== {image.name}: booting, back in Fastboot in about {secs} s' if secs else
          f'== {image.name}: booting; no spesauto=, Fastboot by hand', flush=True)
    boot(image)
    time.sleep(10)
    if not wait(('fastboot',), (secs or 900) + 130, 'reset into Fastboot'):
        return None
    boot(RECOVERY)
    if not wait(('recovery', 'device'), 120, 'recovery'):
        return None
    time.sleep(3)
    OUT.mkdir(parents=True, exist_ok=True)
    log = OUT / f'{image.stem}-{time.strftime("%Y%m%d-%H%M%S")}.txt'
    rc, out = sh(ROOT / 'tools/sweet-log-pull.sh', log, timeout=120)
    if rc:
        print(f'!! log not read: {out.strip()}')
        return None
    print(f'   log: {log.relative_to(ROOT)}', flush=True)
    return log


def phases(text):
    """{phase: text} from the "SPES AUTO: phase NAME" lines; a hand-run log is one phase, "all"."""
    parts = re.split(r'SPES AUTO: phase (\w+)', text)
    if len(parts) == 1:
        return {'all': text}
    return {n: t for n, t in zip(parts[1::2], parts[2::2]) if n != 'end'}


def measure(text):
    gpu = [(int(n), int(us)) for us, n in re.findall(r'the GPU worked (\d+) us on each of (\d+)', text)]
    subs = [(int(n), int(ms)) for n, ms in re.findall(r'RedwoodGPU: (\d+) submissions in (\d+) ms', text)]
    clk = [int(x) for x in re.findall(r'core clock measured (\d+)', text)]
    out = {}
    if gpu and sum(n for n, _ in gpu):
        out['gpu ms/submission'] = sum(n * us for n, us in gpu) / sum(n for n, _ in gpu) / 1000
    if subs and sum(ms for _, ms in subs):
        out['submissions/s'] = 1000 * sum(n for n, _ in subs) / sum(ms for _, ms in subs)
    if clk:
        out['gpu MHz'] = statistics.median(clk)
    out['VA exhausted'] = text.count('no addresses left')
    out['faults'] = len(re.findall(r'backend stopped|GPU fault|device lost', text))
    out['crashes'] = len(re.findall(r'exited due to (?:SIG|signal)|EXC_(?!RESOURCE)', text))
    return out


def report(logs):
    for log in logs:
        text = Path(log).read_text(errors='replace')
        done = 'resetting into Fastboot' in text
        print(f'\n{Path(log).name}: {"complete" if done else "NOT complete (hung, panicked, or run by hand)"}')
        for m in re.findall(r'^.*panic\(cpu.*$', text, re.M)[:2]:
            print('   ', m[:200])
        for name, part in phases(text).items():
            vals = ', '.join(f'{k} {v:.1f}' if isinstance(v, float) else f'{k} {v}' for k, v in measure(part).items())
            print(f'   {name:7} {vals}')


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ('run', 'report', 'status'):
        sys.exit(__doc__)
    if sys.argv[1] == 'status':
        return print(state())
    if sys.argv[1] == 'report':
        return report(sys.argv[2:])
    images = [Path(a).resolve() for a in sys.argv[2:]]
    for p in images + [RECOVERY]:
        if not p.is_file():
            sys.exit(f'missing: {p}')
    logs = []
    for image in images:
        log = run(image)
        if log is None:
            break               # do not run on past a hang: the phone needs a look
        logs.append(log)
    report(logs)


main()
