#!/usr/bin/env python3
"""Re-read Bezgelor's evidence and set each route step's status (`ok`) from it, at a new Bezgelor commit.

    python3 -I tools/levelling/status.py --bez COMMIT [--sweep SWEEP_JSON ...] [--report BOT_REPORT=COMMIT ...]
            [--recording LOG=COMMIT ...] [--check] [route.json ...]   (default: every source in tools/levelling/routes)

Evidence per quest, best first: a recording walked in the real client (`client@<commit>`, with its `rec`; the log of
EldanUI_Levelling/Recorder.lua, a quest counts when it was handed in), a Bezgelor bot run that completed it
(`run@<commit>`; the day-one bot's report, test/support/day_one/report.ex, which names no commit: give the one it
ran on after `=`), a coverage sweep it passed (`sweep@<commit>`); a path mission or a public event counts from a
recording only. A step takes the best evidence for its quest (or mission, or event); with none it keeps its status. A step marked
`broken:<card>` stays so until evidence shows it working; then the change is printed. A step's `fix` (its commit,
after `#<pull request>@` if any) stays while the evidence commit holds the fix; evidence on a commit without it shows
the step works with no fix, and the fix goes. A quest that failed a sweep and has no passing evidence goes
back to `untested` (printed: a regression). The route's `bez` becomes COMMIT and its version goes up by one when a
step changed.

--check: change nothing; exit 1 if a source would change (the route's status is behind the evidence).
Evidence measured on a commit without COMMIT (older, or on a branch that never merged it) is refused (exit 2):
check.py would refuse the statuses it gives. Its age is read from BEZGELOR_DIR's history; a commit that checkout does
not have is warned about.
ponytail: reads the sweep JSON and the bot reports, not the coverage matrix (a sum of the same reports) or the static
audit (Markdown); add a reader when either holds a fact the reports do not.
"""
import argparse
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build import ROUTES, dump, sources  # noqa: E402
from data import behind as git_behind  # noqa: E402
from recording import parse  # noqa: E402

def evidence(sweeps=(), reports=(), recordings=(), faction=None):
    """({quest: (ok, rec)}, {mission: (ok, rec)}, {quest failing a sweep}), the best per quest; with `faction`, only
    the sweep results (results[].faction) and bot runs (config.faction_name) of that faction. A recording counts for
    any faction (the log does not say which).
    ponytail: a walk's faction is not recorded; add it to the recorder if a quest ever differs between them."""
    quests, missions, failed = {}, {}, set()

    # Read in rank order (sweeps, bot runs, recordings): the last evidence put for a quest is its best.
    def put(table, key, kind, commit, rec=None):
        table[key] = ('%s@%s' % (kind, commit), rec)
    for path in sweeps:
        with open(path, encoding='utf-8') as f:
            sw = json.load(f)
        for r in sw['results']:
            if faction and r.get('faction', faction) != faction:
                continue
            if r['status'] == 'pass':
                put(quests, r['quest'], 'sweep', sw['meta']['commit'])
            elif r['status'] == 'fail':
                failed.add(r['quest'])
    for spec in reports:
        path, commit = spec.rsplit('=', 1)
        with open(path, encoding='utf-8') as f:
            run = json.load(f)
        if faction and run.get('config', {}).get('faction_name', faction).lower() != faction:
            continue
        for q in run['quests']:  # a completed quest has completed_ms (and a "completed" event)
            if 'completed_ms' in q or any(e.get('event') == 'completed' for e in q.get('events', [])):
                put(quests, q['id'], 'run', commit)
    for spec in recordings:
        log, commit = spec.rsplit('=', 1)
        rec = os.path.splitext(os.path.basename(log))[0]
        with open(log, encoding='utf-8') as f:
            for _, kind, n, _ in parse(f):
                if kind == 'done' and n:
                    put(quests, n[0], 'client', commit, rec)
                elif kind == 'path' and n:
                    put(missions, n[0], 'client', commit, rec)
                elif kind == 'event' and n:
                    put(missions, ('e', n[0]), 'client', commit, rec)  # an event: with the missions, keyed apart
    return quests, missions, failed - set(quests)


def update(src, quests, missions, failed, bez, behind=None):
    """Set the source's steps from the evidence; returns the changes as lines (empty when nothing changed).
    `behind(a, b)`: commit `a` does not hold `b` (True, False, or None when unknown); without it every fix stays."""
    changes, said = [], set()
    for s in src['steps']:
        key = ('q', s['q']) if 'q' in s else ('m', s['m']) if 'm' in s else ('e', s['e']) if 'e' in s else None
        new = (quests.get(s['q']) if key[0] == 'q' else missions.get(s['m']) if key[0] == 'm'
               else missions.get(key)) if key else None
        old = s.get('ok', 'untested')
        if new:
            ok, rec = new
        elif key and key[0] == 'q' and s['q'] in failed and not old.startswith('broken:'):
            ok, rec = 'untested', None
        else:
            continue
        if ok == old and s.get('rec') == rec:
            continue
        s['ok'] = ok
        fix = s.get('fix')
        if fix and ok != 'untested' and behind and behind(ok.split('@')[1], fix.split('@')[-1]):
            del s['fix']  # it works on a commit without the fix: the fix is not needed
        if rec:
            s['rec'] = rec
        else:
            s.pop('rec', None)
        if key not in said:
            said.add(key)
            kept = ', with fix ' + s['fix'] if s.get('fix') else ''
            why = ' (regression: it failed the sweep)' if ok == 'untested' else \
                ' (no longer broken%s)' % kept if old.startswith('broken:') else ''
            what = {'q': 'quest', 'm': 'mission', 'e': 'event'}[key[0]]
            changes.append('%s %s: %s -> %s%s' % (what, key[1], old, ok, why))
    if changes:
        src['v'] = src.get('v', 1) + 1
    if src.get('bez') != bez:
        changes.append('bez: %s -> %s' % (src.get('bez'), bez))
        src['bez'] = bez
    return changes


def main(argv=None, root=ROUTES, behind=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('routes', nargs='*')
    ap.add_argument('--bez', required=True)
    ap.add_argument('--sweep', action='append', default=[])
    ap.add_argument('--report', action='append', default=[])
    ap.add_argument('--recording', action='append', default=[])
    ap.add_argument('--check', action='store_true')
    a = ap.parse_args(argv)
    if not (a.sweep or a.report or a.recording):
        ap.error('no evidence: give --sweep, --report or --recording')
    if any('=' not in r for r in a.recording):
        ap.error('--recording takes LOG=COMMIT (the Bezgelor commit it was walked on)')
    if any('=' not in r for r in a.report):
        ap.error('--report takes REPORT=COMMIT (the Bezgelor commit the bot ran on: the report does not say)')
    found = {f: evidence(a.sweep, a.report, a.recording, f) for f in {k[0] for k in sources(root)}}
    quests, missions = {}, {}
    for q, m, _ in found.values():
        quests.update(q)
        missions.update(m)
    if behind is None:
        repo = os.environ.get('BEZGELOR_DIR')
        if not repo:
            ap.error('set BEZGELOR_DIR to a Bezgelor checkout (to tell the evidence commits from --bez)')
        behind = lambda c, b: git_behind(repo, c, b)  # noqa: E731
    stale = []
    for c in sorted({ok.split('@')[1] for ok, _ in list(quests.values()) + list(missions.values())}):
        old = behind(c, a.bez)
        if old:
            stale.append(c)
        elif old is None:
            print('warning: evidence commit %s is not in the Bezgelor checkout: its age is unknown' % c)
    if stale:
        print('evidence measured without --bez %s (older, or on a branch without it): %s; measure again, or give the '
              'commit it was measured on as --bez' % (a.bez, ', '.join(stale)))
        return 2
    want = {os.path.abspath(p) for p in a.routes}
    n = 0
    for parts in sources(root).values():
        for src in parts:
            if want and os.path.abspath(src['_path']) not in want:
                continue
            changes = update(src, *found[src['faction']], a.bez, behind)
            for c in changes:
                print('%s: %s' % (src['_file'], c))
            if changes:
                n += 1
                if not a.check:
                    path = src.pop('_path')
                    src.pop('_file')
                    with open(path, 'w', encoding='utf-8') as f:
                        f.write(dump(src))
    if a.check and n:
        print('%d route source(s) behind the evidence; run status.py without --check, then build.py' % n)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
