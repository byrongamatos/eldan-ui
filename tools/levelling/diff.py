#!/usr/bin/env python3
"""What changed between two versions of the levelling routes, for the release notes.

    python3 -I tools/levelling/diff.py OLD NEW

OLD and NEW are each a route source (.json) or a routes folder (tools/levelling/routes, e.g. from an older checkout
or `git worktree`). Per band (faction and levels): the version and Bezgelor commit; quests and path missions added
and removed; quests whose status changed (now working, no longer working, a fix that now carries them); the step
count. Ids only, as the routes hold: the release notes name the quests by hand or from the game.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build import sources  # noqa: E402


def load(path):
    """{(faction, band): [source, ...]} from a source file or a routes folder."""
    if os.path.isdir(path):
        return sources(path)
    with open(path, encoding='utf-8') as f:
        src = json.load(f)
    return {(src['faction'], src['band']): [src]}


def summary(parts):
    """A band's facts: version, bez, step count, {('quest'|'mission', id): (status, fix)}."""
    items = {}
    worst = {'broken': 0, 'untested': 1, 'working': 2}
    for p in parts:
        for s in p['steps']:
            key = ('quest', s['q']) if 'q' in s else ('mission', s['m']) if 'm' in s else None
            if key:
                ok, fix = s.get('ok', 'untested'), s.get('fix')
                have = items.get(key)
                if have and worst[kind(have[0])] <= worst[kind(ok)]:
                    ok = have[0]  # a quest is as good as its worst step
                items[key] = (ok, fix or (have and have[1]) or None)
    return {'v': max(p.get('v', 1) for p in parts), 'bez': parts[-1].get('bez'),
            'steps': sum(len(p['steps']) for p in parts), 'items': items}


def kind(ok):
    return 'broken' if ok.startswith('broken:') else 'untested' if ok == 'untested' else 'working'


def diff(old, new):
    """Release-note lines, one band after another."""
    out = []
    for band in sorted(set(old) | set(new)):
        name = '%s %s' % band
        if band not in old:
            out.append('## %s: new route (%d steps)' % (name, summary(new[band])['steps']))
            continue
        if band not in new:
            out.append('## %s: route removed' % name)
            continue
        a, b = summary(old[band]), summary(new[band])
        lines = []
        for what in ('quest', 'mission'):
            added = sorted(i for t, i in b['items'] if t == what and (t, i) not in a['items'])
            gone = sorted(i for t, i in a['items'] if t == what and (t, i) not in b['items'])
            if added:
                lines.append('- %ss added: %s' % (what, ', '.join(map(str, added))))
            if gone:
                lines.append('- %ss removed: %s' % (what, ', '.join(map(str, gone))))
        for key in sorted(set(a['items']) & set(b['items'])):
            (o, of), (n, nf) = a['items'][key], b['items'][key]
            ko, kn = kind(o), kind(n)
            if ko == kn and of == nf:
                continue
            if kn == 'working' and ko != 'working':
                what = 'now works (%s)' % n
            elif ko == 'working' and kn != 'working':
                what = 'no longer works (%s, was %s)' % (n, o)
            elif ko != kn:
                what = '%s -> %s' % (o, n)
            else:
                what = 'status %s' % n
            if nf != of:
                what += '; fix %s' % nf if nf else '; no fix needed'
            lines.append('- %s %d: %s' % (key[0], key[1], what))
        if b['steps'] != a['steps']:
            lines.append('- steps: %d -> %d' % (a['steps'], b['steps']))
        if lines or (a['v'], a['bez']) != (b['v'], b['bez']):
            out.append('## %s: v%d -> v%d, Bezgelor %s -> %s' % (name, a['v'], b['v'], a['bez'], b['bez']))
            out += lines or ['- no step changed']
    return out


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if len(argv) != 2:
        print(__doc__.strip().splitlines()[2].strip(), file=sys.stderr)
        return 2
    lines = diff(load(argv[0]), load(argv[1]))
    print('\n'.join(lines) if lines else 'No route changed.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
