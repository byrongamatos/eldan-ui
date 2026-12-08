#!/usr/bin/env python3
"""Turn a recorder log (copied from the levelling guide's settings page) into a route source draft.

    python3 -I tools/levelling/recording.py LOG --faction exile --band 1-15 --out ROUTE.json
            [--bez COMMIT] [--force]

The log is one event per line (EldanUI_Levelling/Recorder.lua): accepted quests, objectives advanced, quests done
and path missions and public events, with where the player stood. Each becomes a step at that place, in the order
played: accept, objective (where its count last went up), turn-in, path, event; `src` "recorded", `rec` the log's id
(rec_id). With --bez (the Bezgelor commit the walk was played on) the steps are `client@<commit>`; without, `untested`.
Marks (the player's own notes) are printed, never written: a route holds no text. The draft then goes through check.py like any source.
"""
import argparse
import hashlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build import dump  # noqa: E402


def parse(lines):
    """[(seconds, kind, [numbers], note)] from the log; a line that is not an event is skipped."""
    out = []
    for line in lines:
        parts = line.split()
        if len(parts) < 2 or not parts[0].isdigit():
            continue
        t, kind, rest = int(parts[0]), parts[1], parts[2:]
        n = 4 if kind == 'mark' else len(rest)
        try:
            nums = [int(float(x)) for x in rest[:n]]
        except ValueError:
            continue
        out.append((t, kind, nums, ' '.join(rest[n:]) if kind == 'mark' else ''))
    return out


def rec_id(path):
    """A recording's id in a route (`rec`): the start of its log's SHA-1, so a route names the walk without the log's file
    name (find the log by hashing the candidates)."""
    with open(path, 'rb') as f:
        return hashlib.sha1(f.read()).hexdigest()[:10]


def steps_from(events, rec, ok):
    steps, objective = [], {}
    for t, kind, n, note in events:
        if kind == 'accept' and len(n) >= 5:
            steps.append({'k': 'accept', 'q': n[0], 'w': n[4], 'at': n[1:4]})
        elif kind == 'obj' and len(n) >= 7:
            key = (n[0], n[1])
            if key in objective:
                objective[key].update(w=n[6], at=n[3:6])  # where the count last went up
            else:
                objective[key] = {'k': 'obj', 'q': n[0], 'obj': n[1], 'w': n[6], 'at': n[3:6]}
                steps.append(objective[key])
        elif kind == 'done' and len(n) >= 5:
            steps.append({'k': 'turnin', 'q': n[0], 'w': n[4], 'at': n[1:4]})
        elif kind == 'path' and len(n) >= 5:
            steps.append({'k': 'path', 'm': n[0], 'w': n[4], 'at': n[1:4], 'opt': 1})
        elif kind == 'event' and len(n) >= 5:
            steps.append({'k': 'event', 'e': n[0], 'w': n[4], 'at': n[1:4], 'opt': 1})
        elif kind == 'mark':
            print('mark at %ds (%s): %s' % (t, ', '.join(map(str, n)), note))
    for s in steps:
        s.update(src='recorded', ok=ok, rec=rec)
    return steps


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('log')
    ap.add_argument('--faction', required=True, choices=['exile', 'dominion'])
    ap.add_argument('--band', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--bez')
    ap.add_argument('--force', action='store_true')
    a = ap.parse_args(argv)
    if os.path.exists(a.out) and not a.force:
        ap.error('%s exists; --force overwrites it' % a.out)
    with open(a.log, encoding='utf-8') as f:
        events = parse(f)
    rec = rec_id(a.log)
    steps = steps_from(events, rec, 'client@' + a.bez if a.bez else 'untested')
    worlds = [s['w'] for s in steps]
    src = {'faction': a.faction, 'band': a.band, 'zone': 0, 'w': max(set(worlds), key=worlds.count) if worlds else 0,
           'v': 1, 'bez': a.bez or 'unknown', 'made': 'recording ' + rec, 'steps': steps}
    with open(a.out, 'w', encoding='utf-8') as f:
        f.write(dump(src))
    print('%s: %d steps from %d events' % (a.out, len(steps), len(events)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
