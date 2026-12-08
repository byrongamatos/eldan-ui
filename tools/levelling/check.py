#!/usr/bin/env python3
"""Check the levelling guide's route sources against the game's data and Bezgelor's spawns.

    python3 -I tools/levelling/check.py [route.json ...]     (default: every source in tools/levelling/routes)

Fails (exit 1) on: a quest of the other faction or unknown to the client; a quest before one it needs (in the same
band); a step that needs a position and has none; an NPC with no spawn in the step's world; a level gate lower than
an earlier one; a level gate lower than a quest after it needs (ml); an objective index the quest does not have; quest levels (ql, ml) that are not the client's; a quest marked
optional (opt) that a later quest of the band needs; a path mission or public event the client does not have; a public event's ml that is not the client's minimum level; a step whose
status is `broken:<card>` (a Bezgelor fix is still open: such a route does not ship); a status in no known form, or
`client` without a recording; a status measured on a Bezgelor commit that does not hold the route's `bez` (older, or
on a branch without it: re-measure it, status.py); a top-level field that is not a route field or not in its form, or a note (`tuned`, `made`) holding the
game's words for the route's quests, missions or NPCs; and any text: the only strings a route may hold are the step kind, provenance,
status, fix, recording id and race names (rule 3: the game supplies every word at runtime); a `fix` that is not
the fix's Bezgelor commit (`<commit>` or `#<pull request>@<commit>`); a `cited:` status on a commit the checkout has.
Warns on: an objective with no position (the pointer then uses the quest's map region at runtime); a quest that
needs one not in the band (done before it, or a gap); a status commit the Bezgelor checkout does not have (its age is
unknown), once per commit. A status marked `cited:` names a commit an upstream bot round reported that was never
pushed (rebased away): a citation, not a resolvable commit, so its age is not checked; one warning lists the
quests (and missions) on one, to re-measure. Only bot, sweep and run statuses may be cited.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build import ROUTES, event_level, sources  # noqa: E402
from data import Data, FACTION  # noqa: E402

KINDS = {'accept', 'call', 'item', 'obj', 'turnin', 'goto', 'taxi', 'kill', 'collect', 'use', 'path', 'event',
         'challenge', 'level', 'train', 'buy', 'recall', 'group', 'branch', 'note'}
PLACED = {'accept', 'turnin', 'goto', 'taxi', 'path', 'event', 'buy'}  # the pointer needs these places
SRC = {'derived', 'designed', 'reference', 'recorded', 'guess'}
OK = re.compile(r'^(((cited:)?(bot|sweep|run)|client)@[0-9a-f]{7,40}|untested|broken:\S+)$')
FIX = re.compile(r'^(#\d+@)?[0-9a-f]{7,40}$')  # the fix's Bezgelor commit, after its pull request; never a card id
RACES = {'Human', 'Granok', 'Aurin', 'Draken', 'Mechari', 'Mordesh', 'Chua'}
STRINGS = {'k', 'src', 'ok', 'fix', 'rec'}
NUMBERS = {'q', 'obj', 'm', 'e', 'npc', 'nt', 't', 'item', 'lv', 'w', 'r', 'path', 'cls', 'opt', 'id', 'n', 'from', 'to',
           'od', 'ot', 'pany', 'ql', 'ml'}
LISTS = {'objs', 'at', 'race', 'pre'}


HEAD = {'faction': re.compile(r'^(exile|dominion)$'), 'band': re.compile(r'^\d+-\d+$'),
        'bez': re.compile(r'^([0-9a-f]{7,40}|unknown)$'), 'made': re.compile(r'^(draft|recording) [\w .,=:@/-]*$'),
        'tuned': None, 'zone': int, 'w': int, 'v': int, 'race': list, 'steps': list}


def check_head(src, words=()):
    """A source's top-level fields: only known ones, each of its form. `made` is the command that drafted it (file
    names and options); `tuned` is the author's note on hand changes, naming quests by id, never by their words:
    neither may hold any of `words` (Data.words: the client's titles, objectives and names for the route's steps)."""
    errors = []
    for key in ('tuned', 'made'):
        v = src.get(key)
        hits = sorted(w for w in words if isinstance(v, str) and w in v.lower())
        if hits:
            errors.append('%s holds the game\'s text %r: name quests and NPCs by id' % (key, hits[0]))
    for key, v in src.items():
        if key.startswith('_'):
            continue
        want = HEAD.get(key, False)
        if want is False:
            errors.append('top-level field %r is not a route field' % key)
        elif want is None:
            if not isinstance(v, str):
                errors.append('%s must be a string' % key)
        elif isinstance(want, type):
            if isinstance(v, bool) or not isinstance(v, want):
                errors.append('%s must be %s' % (key, 'a number' if want is int else 'a list'))
        elif not (isinstance(v, str) and want.match(v)):
            errors.append('%s %r is not in its form' % (key, v))
    for r in src.get('race', []) if isinstance(src.get('race'), list) else []:
        if r not in RACES:
            errors.append('race holds %r' % r)
    for key in ('faction', 'band', 'steps'):
        if key not in src:
            errors.append('%s is missing' % key)
    return errors


def check_band(d, faction, parts):
    errors, warnings = [], []
    steps = [(p['_file'], i, s, p.get('bez')) for p in parts for i, s in enumerate(p['steps'])]
    first, last, unknown, needs_in_band, cited = {}, {}, {}, {}, []
    for n, (_, _, s, _) in enumerate(steps):
        for p in s.get('pre', []):
            needs_in_band.setdefault(p, s.get('q'))
        if 'q' in s:
            first.setdefault(s['q'], n)
            last[s['q']] = n
    gate = 0
    for n, (f, i, s, bez) in enumerate(steps):
        where = '%s step %d' % (f, i + 1)

        def err(msg):
            errors.append('%s: %s' % (where, msg))
        for key, v in s.items():
            if key in STRINGS:
                if not isinstance(v, str):
                    err('%s must be a string' % key)
            elif key in NUMBERS:
                if isinstance(v, bool) or not isinstance(v, (int, float)):
                    err('%s must be a number' % key)
            elif key in LISTS:
                bad = [x for x in v if not (x in RACES if key == 'race' else isinstance(x, (int, float)))]
                if not isinstance(v, list) or bad:
                    err('%s holds %r' % (key, bad or v))
                elif key == 'at' and len(v) != 3:
                    err('at must be x, y, z (3 numbers), not %r' % (v,))
            else:
                err('field %r is not a route field (a route holds ids and numbers only)' % key)
        if s.get('k') not in KINDS:
            err('unknown kind %r' % s.get('k'))
            continue
        ok = s.get('ok', 'untested')
        if not OK.match(ok):
            err('status %r is not client@<commit>, [cited:]bot|sweep|run@<commit>, untested or broken:<card>' % ok)
        elif ok.startswith('broken:'):
            err('broken (%s): a Bezgelor fix is open; a route with a broken step does not ship' % ok[7:])
        at = ok.split('@')[1] if '@' in ok else None
        if ok.startswith('cited:'):
            cited.append(s.get('q', s.get('m')))
            if at and bez and d.behind(at, bez) is not None:
                err('status %s cites a commit the Bezgelor checkout has: not a citation, give it uncited' % ok)
        elif at and bez:
            old = d.behind(at, bez)
            if old:
                err('status %s was measured on a commit without the route\'s Bezgelor commit %s: re-measure it '
                    '(status.py)' % (ok, bez))
            elif old is None:
                unknown.setdefault(at, []).append(where)
        if 'fix' in s and not FIX.match(str(s['fix'])):
            err('fix %r is not a Bezgelor commit, or #<pull request>@<commit>' % (s['fix'],))
        if ok.startswith('client@') and 'rec' not in s:
            err('status client needs the recording it was walked in (rec)')
        if s.get('src', 'derived') not in SRC:
            err('provenance %r is not one of %s' % (s.get('src'), ', '.join(sorted(SRC))))
        q = d.quests.get(s['q']) if 'q' in s else None
        if 'q' in s and not q:
            err('quest %r is not in the client' % (s['q'],))
            continue
        if q and q['questPlayerFactionEnum'] not in (FACTION[faction], 2):
            err('quest %d is for the other faction' % s['q'])
        if q and n == first[s['q']]:
            need, anyof = d.prereqs(s['q'])
            if s.get('pre', []) != need or bool(s.get('pany')) != (anyof and bool(need)):
                err('quest %d: pre/pany must be what the client says it needs (%s%s)' % (
                    s['q'], need, ', any one' if anyof else ''))
            lv = d.levels(s['q'])
            if gate and lv.get('ml', 0) > gate:
                err('quest %d needs level %d, after a level gate of %d: raise the gate' % (s['q'], lv['ml'], gate))
            if s.get('ql') != lv['ql'] or s.get('ml') != lv.get('ml'):
                err('quest %d: ql/ml must be the client\'s levels (ql %d%s)' % (
                    s['q'], lv['ql'], ', ml %d' % lv['ml'] if 'ml' in lv else ''))
            if s.get('opt') and s['q'] in needs_in_band:
                err('quest %d is optional but quest %d in this band needs it' % (s['q'], needs_in_band[s['q']]))
            have = [p for p in need if p in last and last[p] < n]
            later = [p for p in need if p in first and first[p] > n]
            if later and not (anyof and have):
                err('quest %d comes before %s, which it needs' % (s['q'], ', '.join(map(str, later))))
            missing = [p for p in need if p not in first]
            if missing and not (anyof and have) and not later:
                warnings.append('%s: quest %d needs %s, not in this band' % (where, s['q'], ', '.join(map(str, missing))))
        if q:
            slots = d.objectives_of(s['q'])
            for o in s.get('objs', []) + ([s['obj']] if 'obj' in s else []):
                if not (0 <= o < len(slots) and slots[o] is not None):
                    err('quest %d has no objective %d (its slots: %s)' % (
                        s['q'], o, ', '.join(str(i) for i, x in enumerate(slots) if x is not None) or 'none'))
        if s['k'] in PLACED and not s.get('at'):
            err('a %s step needs a position' % s['k'])
        if s['k'] == 'obj' and not s.get('at'):
            warnings.append('%s: objective with no position (the quest map region at runtime)' % where)
        if 'npc' in s and not d.spawned(s.get('w'), s['npc']):
            err('NPC %d has no spawn in world %s' % (s['npc'], s.get('w')))
        if s['k'] == 'path' and s.get('m') not in d.missions:
            err('path mission %r is not in the client' % s.get('m'))
        if s['k'] == 'event' and s.get('e') not in d.events:
            err('public event %r is not in the client' % s.get('e'))
        elif s['k'] == 'event' and s.get('ml') != event_level(d.events[s['e']]):
            err('public event %d: ml must be the level the client says it needs (%s)' % (
                s['e'], event_level(d.events[s['e']])))
        if s['k'] == 'level':
            if s.get('lv', 0) < gate:
                err('level gate %s is lower than the one before (%d)' % (s.get('lv'), gate))
            gate = max(gate, s.get('lv', 0))
    for at, where in sorted(unknown.items()):
        warnings.append('status commit %s (%d steps, first %s) is not in the Bezgelor checkout: its age is unknown' % (
            at, len(where), where[0]))
    if cited:
        warnings.append('steps on a cited status only (an upstream round, its age unknown): %s; re-measure them with a '
                        'bot run or a client walk' % ', '.join(str(x) for x in sorted(set(cited), key=str)))
    return errors, warnings


def main(argv=None, d=None, root=ROUTES):
    argv = sys.argv[1:] if argv is None else argv
    bands = sources(root)
    if argv:
        want = {os.path.abspath(a) for a in argv}
        bands = {k: [p for p in v if os.path.abspath(p['_path']) in want] for k, v in bands.items()}
        bands = {k: v for k, v in bands.items() if v}
    d = d or Data()
    errors = []
    for (faction, band), parts in sorted(bands.items()):
        e, w = check_band(d, faction, parts)
        e = ['%s: %s' % (p['_file'], m) for p in parts for m in check_head(p, d.words(p['steps']))] + e
        for msg in w:
            print('warning: ' + msg)
        for msg in e:
            print('error: ' + msg)
        n = sum(len(p['steps']) for p in parts)
        print('%s %s: %d steps, %d errors, %d warnings' % (faction, band, n, len(e), len(w)))
        errors += e
    return 1 if errors else 0


if __name__ == '__main__':
    sys.exit(main())
