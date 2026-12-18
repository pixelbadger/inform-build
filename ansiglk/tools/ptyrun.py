#!/usr/bin/env python3
"""Run a program in a pseudo-terminal, feed it scripted input, capture output.

usage: ptyrun.py [--cols N] [--rows N] --out CAPTURE [--step STEP]... -- CMD...

Steps run in order:
  w<ms>      wait (while capturing output)
  k<text>    send text; escapes like \\r, \\x1b and \\u2580 are decoded
  m<name>    mark: note the current capture length in CAPTURE.marks
  r<c>x<r>   resize the terminal to c columns, r rows (sends SIGWINCH)
After the last step the program is killed if it is still running.
"""
import argparse, fcntl, os, pty, select, signal, struct, sys, termios, time

ap = argparse.ArgumentParser()
ap.add_argument('--cols', type=int, default=100)
ap.add_argument('--rows', type=int, default=30)
ap.add_argument('--out', required=True)
ap.add_argument('--step', action='append', default=[])
ap.add_argument('cmd', nargs='+')
a = ap.parse_args()

def setsize(fd, cols, rows):
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', rows, cols, 0, 0))

pid, fd = pty.fork()
if pid == 0:
    os.environ['TERM'] = 'xterm-256color'
    os.environ['COLORTERM'] = 'truecolor'
    os.execvp(a.cmd[0], a.cmd)
setsize(fd, a.cols, a.rows)
buf = bytearray()
marks = []
alive = True

def pump(secs):
    global alive
    end = time.time() + secs
    while alive and time.time() < end:
        r, _, _ = select.select([fd], [], [], max(0, min(0.05, end - time.time())))
        if r:
            try:
                data = os.read(fd, 1 << 16)
            except OSError:
                alive = False
                return
            if not data:
                alive = False
                return
            buf.extend(data)

pump(0.3)
for st in a.step:
    kind, arg = st[0], st[1:]
    if kind == 'w':
        pump(int(arg) / 1000)
    elif kind == 'k':
        if alive:
            os.write(fd, arg.encode('utf-8').decode('unicode_escape').encode('utf-8'))
        pump(0.15)
    elif kind == 'm':
        pump(0.15)
        marks.append(f'{arg} {len(buf)}')
    elif kind == 'r':
        c, r = arg.split('x')
        setsize(fd, int(c), int(r))
        os.kill(pid, signal.SIGWINCH)
        pump(0.3)
pump(0.2)
if alive:
    try:
        os.kill(pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    pump(0.3)
try:
    _, status = os.waitpid(pid, 0)
except ChildProcessError:
    status = 0
open(a.out, 'wb').write(bytes(buf))
open(a.out + '.marks', 'w').write('\n'.join(marks) + '\n')
print(f'captured {len(buf)} bytes, exit status {status}, marks: {marks}')
