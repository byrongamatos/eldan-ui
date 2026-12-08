"""The facts the levelling tools read: the client's study tables and Bezgelor's spawn files and reports.

Only ids, positions and numbers leave this module. The client's text is read for one thing only: `words`, so that
check.py can refuse it in a route's notes.

    BEZGELOR_DATA_DIR  the client's tables (default ~/.local/share/bezgelor/data)
    BEZGELOR_DIR       a Bezgelor checkout (required): spawns, starter drops, its history for the status commits
"""
import collections
import json
import math
import os
import subprocess

OBJECTIVES = ('objective0', 'objective01', 'objective02', 'objective03', 'objective04', 'objective05')
PRE = ('preq_quest0', 'preq_quest01', 'preq_quest02')
NO_PATH = 4294967295  # subMissionPathType of a quest for every path
FACTION = {'exile': 0, 'dominion': 1}  # questPlayerFactionEnum; 2 is both
MISSION_FACTION = {'exile': 1, 'dominion': 2}  # pathMissionFactionEnum; 0 is both
# QuestObjective types whose data is a creature (kill, activate, talk to...); the others that point at units name a
# TargetGroup. ponytail: read from the pilot's objectives, not a full list of the client's types; an objective of
# another type finds no spawn and falls back to the quest's map region at runtime.
CREATURE_OBJECTIVES = {2, 3, 5, 12}


def load(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)


def rows(path):
    d = load(path)
    return d if isinstance(d, list) else next(v for v in d.values() if isinstance(v, list))


def dist(a, b):
    return math.hypot(a[0] - b[0], a[2] - b[2])


def nearest(points, to):
    """The point nearest `to` (x, z), or the first when there is nothing to be near."""
    if not points:
        return None
    return min(points, key=lambda p: dist(p, to)) if to else points[0]


def spot(pos):
    return [round(pos[0]), round(pos[1]), round(pos[2])]


def behind(repo, a, b):
    """Data.behind on the Bezgelor checkout `repo`, uncached."""
    git = ['git', '-C', repo]
    have = all(subprocess.run(git + ['rev-parse', '--verify', '--quiet', c + '^{commit}'],
                              capture_output=True).returncode == 0 for c in (a, b))
    return subprocess.run(git + ['merge-base', '--is-ancestor', b, a], capture_output=True).returncode != 0 if have else None


class Data:
    def __init__(self, client=None, bez=None):
        self.client = client or os.environ.get('BEZGELOR_DATA_DIR') or os.path.expanduser('~/.local/share/bezgelor/data')
        self.bez = bez or os.environ.get('BEZGELOR_DIR')
        if not self.bez:
            raise SystemExit('set BEZGELOR_DIR to a Bezgelor checkout (its spawns and history)')
        self.dir = os.path.join(self.bez, 'apps', 'bezgelor_data', 'priv', 'data')
        self.quests = {r['ID']: r for r in self.table('quests.json')}
        self.objectives = {r['ID']: r for r in self.table('quest_objectives.json')}
        self.locations = {r['ID']: r for r in self.table('world_locations.json')}
        self.groups = {r['ID']: r for r in self.table('TargetGroup.json')}
        self.missions = {r['ID']: r for r in self.table('path_missions.json')}
        self.episodes = {r['ID']: r for r in self.table('path_episodes.json')}
        self.events = {r['ID']: r for r in self.table('public_events.json')}
        self.names = {r['id']: r.get('name_text_id') or 0 for r in self.table('creatures.json')}
        self.givers, self.receivers = collections.defaultdict(list), collections.defaultdict(list)
        for part in ('creatures_part1.json', 'creatures_part2.json', 'creatures_part3.json', 'creatures_part4.json'):
            for c in self.table(part):
                for i in range(25):
                    if c.get('questIdGiven%02d' % i):
                        self.givers[c['questIdGiven%02d' % i]].append(c['ID'])
                    if c.get('questIdReceive%02d' % i):
                        self.receivers[c['questIdReceive%02d' % i]].append(c['ID'])
        self.spawns = collections.defaultdict(lambda: collections.defaultdict(list))  # world -> creature -> [pos]
        for z in self.json('creature_spawns.json')['zone_spawns']:
            for s in z['creature_spawns']:
                self.spawns[z['world_id']][s['creature_id']].append(s['position'])
        self.designed = set()  # (world, creature) placed by Bezgelor's designed spawns
        for s in self.json('designed_spawns.json')['spawns']:
            self.spawns[s['world_id']][s['creature_id']].append(s['position'])
            self.designed.add((s['world_id'], s['creature_id']))
        self._behind = {}
        self.drops = {d['quest_id']: d for d in self.json('quest_starter_drops.json')['drops']}

    def table(self, name):
        return rows(os.path.join(self.client, name))

    def json(self, name):
        return load(os.path.join(self.dir, name))

    def behind(self, a, b):
        """Whether a status measured at commit `a` is behind the route's Bezgelor commit `b`: `a` does not hold `b` (it
        is older, or on a branch that never merged `b`). True, False (`a` is `b` or after it), or None when the
        Bezgelor checkout does not have one of them (its age is then unknown)."""
        key = (a, b)
        if key not in self._behind:
            self._behind[key] = behind(self.bez, a, b)
        return self._behind[key]

    def commit(self):
        r = subprocess.run(['git', '-C', self.bez, 'rev-parse', '--short=8', 'HEAD'], capture_output=True, text=True)
        return r.stdout.strip() or 'unknown'

    def objectives_of(self, qid):
        """The quest's objectives by slot (the client's GetObjectiveCompleted index counts slots): None for an empty
        slot or one missing from the table, so a later objective keeps its slot's index."""
        q = self.quests[qid]
        out = [self.objectives.get(q[k]) if q.get(k) else None for k in OBJECTIVES]
        while out and out[-1] is None:
            out.pop()
        return out

    def prereqs(self, qid):
        """(quests, any): the quests needed first; any=True when one of them is enough (preq_flags bit 1)."""
        q = self.quests[qid]
        return [q[k] for k in PRE if q.get(k)], bool(q.get('preq_flags', 0) & 1)

    def levels(self, qid):
        """A quest's levels for its first route step: ql its level (outlevelled is measured from it), ml the level it
        needs to be accepted, when above 1."""
        q = self.quests[qid]
        out = {'ql': q['conLevel']}
        if q.get('preq_level', 0) > 1:
            out['ml'] = q['preq_level']
        return out

    def needed(self):
        """Every quest some quest of the client needs first (the rest are side quests)."""
        if not hasattr(self, '_needed'):
            self._needed = {q[k] for q in self.quests.values() for k in PRE if q.get(k)}
        return self._needed

    def words(self, steps):
        """The client's words about these steps' quests (titles, objectives), path missions and NPCs (names): what a
        route's free text (its `tuned` and `made` notes) must not hold. Lower case, 4 letters or more."""
        if not hasattr(self, '_texts'):
            path = os.path.join(self.client, 'texts.json')
            self._texts = load(path)['texts'] if os.path.exists(path) else {}
        ids = []
        for s in steps:
            q = self.quests.get(s.get('q'))
            if q:
                ids.append(q.get('localizedTextIdTitle'))
                for o in self.objectives_of(s['q']):
                    ids += [o.get('localizedTextIdFull'), o.get('localizedTextIdShort')] if o else []
            m = self.missions.get(s.get('m'))
            if m:
                ids.append(m.get('localizedTextIdName'))
            e = self.events.get(s.get('e'))
            if e:
                ids.append(e.get('localizedTextIdName'))
            ids.append(self.names.get(s.get('npc')))
        out = {self._texts.get(str(i), '').strip().lower() for i in ids if i}
        return {w for w in out if len(w) >= 4}

    def spawned(self, world, cid):
        return self.spawns.get(world, {}).get(cid, [])

    def objective_at(self, world, o, near):
        """Where an objective is done in `world`: its map location, else its target's spawns (a creature, or a
        target group's members), else None (the pointer then uses the quest's map region at runtime)."""
        locs = [self.locations.get(o['worldLocationsIdIndicator%02d' % i]) for i in range(4)]
        locs = [[l['position0'], l['position1'], l['position2']] for l in locs if l and l['worldId'] == world]
        if locs:
            return nearest(locs, near)
        if o['type'] in CREATURE_OBJECTIVES:
            return nearest(self.spawned(world, o['data']), near)
        return nearest([p for c in self.members(o['data']) for p in self.spawned(world, c)], near)

    def members(self, gid, depth=0):
        """A TargetGroup's creatures: type 1 lists creatures, type 11 lists other groups."""
        g = self.groups.get(gid)
        if not g or depth > 3:
            return []
        ids = [g['data%d' % i] for i in range(7) if g.get('data%d' % i)]
        return ids if g['type'] == 1 else [c for i in ids for c in self.members(i, depth + 1)]
