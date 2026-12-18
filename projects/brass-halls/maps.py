#!/usr/bin/env python3
"""Floor maps for BRASS HALLS, with a validator and an Inform 6 code generator.

Legend: # brass wall  % iron wall  | pipe wall  = stone wall  + grille wall
        D sliding door  X exit lift (a wall you USE)  . floor
        P player start  C clanker  H oil can (health)  A rivet box (ammo)
        L lamp (decoration)
Run it to validate the maps; with --emit it also prints the Inform 6
routines that load them (make_extension.py uses that).
"""
import sys
from collections import deque

FLOORS = [
 ("The Boiler Gallery", 0, [
  "########################",
  "#P.....#....L....#.....#",
  "#......D.........D..C..#",
  "#..H...#..C...C..#.....#",
  "####D###.........###D###",
  "#......#####D#####.....#",
  "#..A...|.........|..C..#",
  "#......|..L...L..D.....#",
  "#..C...|.........|..H..#",
  "#......|####D####|.....#",
  "###D####.........###D###",
  "#......#....C....#.....#",
  "#..L...D.........D..A..#",
  "#......#.........#.....#",
  "%%%%D%%%%%%%D%%%%%%%D%%%",
  "%......%.........%.....%",
  "%..H...D....L....D..C..%",
  "%......%.........%.....%",
  "%%%%%%%%%%%%D%%%%%%%%%%%",
  "=.........=...=........=",
  "=..A......D...D....L...=",
  "=.........=...=........=",
  "=.........=...=........X",
  "========================",
 ]),
 ("The Pump Rooms", 1, [
  "||||||||||||||||||||||||",
  "|P....|.......|.......X|",
  "|.....|...C...|..C.....|",
  "|.....D.......D........|",
  "|..A..|.......|...H....|",
  "||D||||||D||||||||D|||||",
  "|......|.........|.....|",
  "|..C...|..L...L..|..C..|",
  "|......D.........D.....|",
  "|..H...|.........|..A..|",
  "|......|....C....|.....|",
  "|||D||||.........||||D||",
  "%......%.........%.....%",
  "%..L...%%%%D%%%%%%..C..%",
  "%......%.........%.....%",
  "%..C...D....H....D.....%",
  "%......%.........%..L..%",
  "%%%D%%%%%%%%D%%%%%%%D%%%",
  "=......=.........=.....=",
  "=..A...D...C.....D..C..=",
  "=......=.........=.....=",
  "=..L...=....A....=..H..=",
  "=......=.........=.....=",
  "========================",
 ]),
 ("The Governor's Vault", 3, [
  "########################",
  "#X.....#.....#.........#",
  "#......D..C..D....C....#",
  "#..C...#.....#.........#",
  "#......#.....####D######",
  "###D####..A..#.........#",
  "+.......L....D..C...H..+",
  "+..C.........##........+",
  "+.......L.....####D#####",
  "++++D++++++D+++........+",
  "%......%.......%...C...%",
  "%..H...D...C...D.......%",
  "%......%.......%...A...%",
  "%%%D%%%%%%%D%%%%%%%D%%%%",
  "=.........=.....=......=",
  "=..C......D..L..D...C..=",
  "=.........=.....=......=",
  "=====D=======D=====D====",
  "|......|..........|....|",
  "|..A...D....C.....D..H.|",
  "|......|..........|....|",
  "|..L...|.....P....|..C.|",
  "|......|..........|....|",
  "||||||||||||||||||||||||",
 ]),
]

WALLS = "#%|=+DX"
WALK = ".PCHAL"

def check(name, rows):
    errs = []
    if len(rows) != 24:
        errs.append(f"{len(rows)} rows")
    for y, r in enumerate(rows):
        if len(r) != 24:
            errs.append(f"row {y} has {len(r)} chars")
    if errs:
        return errs
    for y in range(24):
        for x in range(24):
            c = rows[y][x]
            if c not in WALLS + WALK:
                errs.append(f"bad char {c!r} at {x},{y}")
            if (x in (0, 23) or y in (0, 23)) and c not in "#%|=+X":
                errs.append(f"border gap {c!r} at {x},{y}")
    starts = [(x, y) for y in range(24) for x in range(24) if rows[y][x] == "P"]
    if len(starts) != 1:
        errs.append(f"{len(starts)} starts")
        return errs
    seen = {starts[0]}
    q = deque(seen)
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if (nx, ny) not in seen and rows[ny][nx] in WALK + "D":
                seen.add((nx, ny))
                q.append((nx, ny))
    exits = [(x, y) for y in range(24) for x in range(24) if rows[y][x] == "X"]
    if not exits:
        errs.append("no exit")
    elif not any((x + dx, y + dy) in seen for x, y in exits
                 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
        errs.append("exit unreachable")
    unreached = [c for y in range(24) for x in range(24)
                 if (c := rows[y][x]) in "CHAL" and (x, y) not in seen]
    if unreached:
        errs.append(f"unreachable things: {unreached}")
    # Doors should sit between two walls (on one axis) so they read as doors.
    for y in range(1, 23):
        for x in range(1, 23):
            if rows[y][x] == "D":
                h = rows[y][x-1] in WALLS and rows[y][x+1] in WALLS
                v = rows[y-1][x] in WALLS and rows[y+1][x] in WALLS
                if not (h or v):
                    errs.append(f"door at {x},{y} not set in a wall")
    return errs

def emit():
    out = []
    for i, (name, ang, rows) in enumerate(FLOORS, 1):
        out.append(f"[ BrFloor{i};")
        for y, r in enumerate(rows):
            out.append(f'\tBrRow({y}, "{r}");')
        out.append(f"\tbr_startang = {ang * 256};")
        out.append("];")
        out.append("")
    return "\n".join(out)

ok = True
for name, ang, rows in FLOORS:
    errs = check(name, rows)
    n = sum(r.count("C") for r in rows)
    print(f"{name}: {'OK' if not errs else errs}  clankers={n}", file=sys.stderr)
    ok = ok and not errs
if "--emit" in sys.argv:
    print(emit())
sys.exit(0 if ok else 1)
