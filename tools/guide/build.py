#!/usr/bin/env python3
"""Build the Adventure Guide's data (EldanUI_Guide/Data/*.lua) from a Bezgelor checkout.

    python3 -I tools/guide/build.py --bezgelor DIR [--check]     (or set BEZGELOR_DIR)

Reads Bezgelor's committed data (apps/bezgelor_data/priv/data) and, for ids and positions only, a few client tables
from BEZGELOR_DATA_DIR (default ~/.local/share/bezgelor/data, Bezgelor's own default). What it writes: ids, coordinates, numbers, Bezgelor's
status per part, and names only where Bezgelor's committed data (or its ground-truth facts) already has them. Item,
spell, zone and continent names come from the client at runtime. Nothing from the client's tables is written as text:
an entry with no shippable name carries `text`, the client's own text id (a number), which the addon turns into a
name with Apollo.GetString at runtime.

Status per part: "implemented", "partial", "missing" or "guess", from Bezgelor's provenance labels (reference,
derived and captured data count as implemented; guess and designed values as guess). `prov` keeps Bezgelor's label.

The retail layer (`retail` on an entry) comes from Bezgelor's ground-truth facts
(apps/bezgelor_data/priv/data/ground_truth/jabbithole_*.json, made by tools/ground_truth/build_facts.py) when they
are there; without them the guide ships the status layer alone.

Path missions (lists soldier, settler, scientist, explorer) come from the client's PathMission and PathEpisode rows
(ids, types, text ids, locations) and Bezgelor's path_mission_targets.json (whether their targets are built).

--check: exit 1 if the files on disk differ from what this run would write.
"""
import argparse
import collections
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, 'EldanUI_Guide', 'Data')

IMPLEMENTED = {'reference', 'derived', 'captured', 'both', 'ours', 'jabbithole'}
CREATURE_SPAWN = 0  # creature_spawns entity_type of creatures (10, 13, 32 are props, objects and the like)
TRAINER = 'trainer'
SERVICE = {'banker', 'guild_bank', 'shared_realm_bank', 'auctioneer', 'commodity_broker', 'credd_exchange', 'stylist'}
# Challenge types Bezgelor counts (BezgelorWorld.Challenge): Combat 0, Ability 1, General 2, Item 4, Collect 5,
# ChecklistActivate 7. A Collect challenge with no reward pane has nothing to count.
CHALLENGE_TYPES = {0, 1, 2, 4, 5, 7}
# Path missions: PathMission.pathTypeEnum (the client's PlayerPathType) -> the guide's list.
PATHS = {0: 'soldier', 1: 'settler', 2: 'scientist', 3: 'explorer'}


def status(prov):
    if prov is None:
        return None
    return 'implemented' if prov in IMPLEMENTED else 'guess'


def load(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)


def rows(path):
    d = load(path)
    if isinstance(d, list):
        return d
    return next(v for v in d.values() if isinstance(v, list))


def pin(pos):
    """A map pin: [x, z] (y is up), to a tenth of a unit."""
    return [round(pos[0], 1), round(pos[2], 1)]


class Data:
    def __init__(self, bez, client):
        self.dir = os.path.join(bez, 'apps', 'bezgelor_data', 'priv', 'data')
        self.client = client
        self.commit = subprocess.run(['git', '-C', bez, 'rev-parse', '--short=8', 'HEAD'], capture_output=True,
                                     text=True).stdout.strip() or 'unknown'
        g = self.json('guess_index.json')
        self.guess = g
        self.top = {int(k): int(v) for k, v in g['zones'].items()}  # any WorldZone -> its top zone
        self.rated = {int(k): v for k, v in g['rated_zones'].items()}
        # A WorldZone's own map (the id the client's ZoneMapWindow:SetZone takes): of its MapZone rows, a top-most one
        # (no parent) that is not an adventure's copy (flag 2: Northern Wilds also has "Northern Wilds Adventure" on
        # its own continent), lowest id first. Its continent and name are the zone's.
        primary = {}
        for r in sorted(self.ctable('MapZone.json'), key=lambda r: (bool(r.get('mapZoneIdParent')), (r.get('flags') or 0) & 2, r['ID'])):
            if r['worldZoneId'] and r['worldZoneId'] not in primary:
                primary[r['worldZoneId']] = r
        self.continent_of_zone = {z: r['mapContinentId'] for z, r in primary.items() if r['mapContinentId']}
        self.map_of_zone = {z: r['ID'] for z, r in primary.items()}
        self.locations = {r['ID']: r for r in self.ctable('world_locations.json')}
        # Which text ids the client has (only the ids: no text is read or written).
        self.has_text = {int(k) for k in load(os.path.join(client, 'texts.json'))['texts']}
        # Text ids (numbers only) the addon resolves with Apollo.GetString: creature names, zone names.
        creatures = self.ctable('creatures.json')
        self.creature_text = {r['id']: r['name_text_id'] for r in creatures if r.get('name_text_id')}
        self.creation_type = {r['id']: r.get('creation_type') or 0 for r in creatures}
        self.zone_text = {z: r['localizedTextIdName'] for z, r in primary.items() if r.get('localizedTextIdName')}
        self.zone_world = {}  # top zone -> world, from where things stand
        self.spawns = collections.defaultdict(list)  # creature id -> [(world, top zone, position)]
        self.placed = set()  # every Creature2 id placed in the world, props and objects too
        for z in self.json('creature_spawns.json')['zone_spawns']:
            for s in z['creature_spawns']:
                self.placed.add(s['creature_id'])
                if s['entity_type'] == CREATURE_SPAWN:
                    self.add_spawn(z['world_id'], s['area_id'], s['creature_id'], s['position'])
        for s in self.json('designed_spawns.json')['spawns']:
            self.placed.add(s['creature_id'])
            self.add_spawn(s['world_id'], s['area_id'], s['creature_id'], s['position'])
        self.abilities = self.json('creature_abilities.json')['creatures']
        self.retail = self.facts()

    def json(self, name):
        return load(os.path.join(self.dir, name))

    def ctable(self, name):
        return rows(os.path.join(self.client, name))

    def add_spawn(self, world, area, cid, pos):
        top = self.top.get(area)
        self.spawns[cid].append((world, top, pos))
        if top:
            self.zone_world.setdefault(top, world)

    def facts(self):
        """The retail layer: Bezgelor's ground-truth facts by Creature2 id, if built ({} until the harvest is in)."""
        d = os.path.join(self.dir, 'ground_truth')
        out = collections.defaultdict(dict)
        for name, key in (('jabbithole_creatures.json', 'creature'), ('jabbithole_drops.json', 'drops'),
                          ('jabbithole_vendors.json', 'vendor')):
            p = os.path.join(d, name)
            if os.path.exists(p):
                for cid, rec in load(p)['creatures'].items():
                    out[int(cid)][key] = rec
        return out

    def location(self, wl):
        """(world, top zone, position) of a WorldLocation2 id, or None."""
        r = self.locations.get(wl)
        if not r:
            return None
        return r['worldId'], self.top.get(r['worldZoneId']), [r['position0'], r['position1'], r['position2']]


def drops_status(data, cid):
    g = data.guess['creatures'].get(str(cid), {})
    return 'guess' if any(x.get('what') == 'drops' for x in g.get('guesses', [])) else None


ELITE_RANKS = {'Superior', 'Prime'}


def notable(f, creation_type=0):
    """A named or elite mob by its retail facts: Superior or Prime, or a group or raid mob. A retail page ranks every
    creature you fight, so one with no rank is an object, a hazard or an NPC (control panels, cannons, crates, Spore
    Cloud). With no retail page, any Creature2 that is not an object type (creation_type 0)."""
    c = (f or {}).get('creature')
    if not c:
        return creation_type == 0
    rank, kind = (c.get('rank') or {}).get('value'), (c.get('eliteness') or {}).get('value')
    if not rank and not kind:
        return False
    return rank in ELITE_RANKS or kind not in (None, '', 'Solo')


def retail_of(data, cid):
    """Retail facts for an entry: name, level, rank, abilities, drops, stock, each value with its snapshot."""
    f = data.retail.get(cid)
    if not f:
        return None
    out = {}
    c = f.get('creature') or {}
    for key in ('level', 'health', 'rank', 'eliteness'):
        if key in c:
            out[key] = c[key]['value']
    if 'abilities' in c:
        out['abilities'] = [a['spell4_id'] for a in c['abilities']['value']]
    if 'drops' in f:
        items = f['drops']['drops']['value']['items']
        out['drops'] = [x[0] for x in items]
        # Each drop's share of all the drops recorded for this creature, in %: not a chance per kill.
        total = sum(x[1] for x in items) or 1
        out['dropPct'] = [round(100 * x[1] / total, 1) for x in items]
    if 'vendor' in f:
        out['stock'] = [x[0] for x in f['vendor']['stock']['value']]
    # The archive snapshot the facts come from (date only).
    for fact in (c.get('abilities'), c.get('level'), (f.get('drops') or {}).get('drops'), (f.get('vendor') or {}).get('stock')):
        if fact and fact.get('snapshot'):
            out['snapshot'] = fact['snapshot'][:10]
            break
    return out or None


def spots(data, cid):
    """Per top zone: (world, count, representative pin). The pin is the spawn nearest the zone's centre of spawns."""
    by = collections.defaultdict(list)
    for world, top, pos in data.spawns.get(cid, []):
        if top:
            by[top].append((world, pos))
    out = {}
    for top, lst in by.items():
        cx = sum(p[0] for _, p in lst) / len(lst)
        cz = sum(p[2] for _, p in lst) / len(lst)
        world, pos = min(lst, key=lambda wp: (wp[1][0] - cx) ** 2 + (wp[1][2] - cz) ** 2)
        out[top] = (world, len(lst), pin(pos))
    return out


class Guide:
    def __init__(self, data):
        self.data = data
        self.zones = {}
        self.instances = {}
        self.names = collections.Counter()  # (category, has name)

    def zone(self, top, world=None):
        if top not in self.zones:
            rated = self.data.rated.get(top, {})
            z = {'id': top, 'world': world or self.data.zone_world.get(top)}
            if self.data.map_of_zone.get(top):
                z['map'] = self.data.map_of_zone[top]
            if self.data.zone_text.get(top):
                z['text'] = self.data.zone_text[top]
            if rated:
                z['rating'], z['kind'] = rated['level'], rated['kind']
            self.zones[top] = z
        return self.zones[top]

    def add(self, top, category, entry, world=None):
        if not top:
            self.names[('nozone', category)] += 1
            return
        self.names[(category, 'name' in entry or 'text' in entry)] += 1
        self.zone(top, world).setdefault(category, []).append(entry)

    def creatures(self, cids, category, extra=None):
        for cid in sorted(cids):
            for top, (world, n, at) in sorted(spots(self.data, cid).items()):
                e = {'id': cid, 'at': at, 'count': n, 'status': self.creature_status(cid)}
                e.update(extra(cid) if extra else {})
                if 'name' not in e and self.data.creature_text.get(cid):
                    e['text'] = self.data.creature_text[cid]
                r = retail_of(self.data, cid)
                if r:
                    e['retail'] = r
                    if r.get('rank'):
                        e['rank'] = r['rank']
                # Bezgelor's own ability list (spell ids; the client names them), shown until retail facts give one.
                a = self.data.abilities.get(str(cid))
                if a and a.get('abilities') and not (r and r.get('abilities')):
                    e['abilities'] = [i for i in a['abilities'] if isinstance(i, int)]
                self.add(top, category, e, world)

    def creature_status(self, cid, spawned=True):
        s = {'spawned': 'implemented'} if spawned else {}
        a = self.data.abilities.get(str(cid))
        s['abilities'] = status(a.get('provenance')) if a else None
        s['drops'] = drops_status(self.data, cid)
        return {k: v for k, v in s.items() if v}

    def build(self):
        d = self.data
        # Named and elite mobs: a retail rank of Superior or Prime, or a group or raid mob; without retail facts, the
        # creatures a retail page lists (Bezgelor's creature_abilities from Jabbithole) that are not objects. Ordinary
        # mobs (Fodder, Minion, Grunt, Challenger), vendors, objects and hazards stay out (see notable).
        retail_listed = {int(c) for c, v in d.abilities.items() if v.get('source') in ('jabbithole', 'both')}
        self.creatures({c for c in retail_listed | set(d.retail) if notable(d.retail.get(c), d.creation_type.get(c, 0))}, 'mobs')
        # Vendors, trainers and services, with Bezgelor's stock status (reference = the archived retail list).
        stock = {v['creature_id']: v for v in d.json('vendor_stock.json')['vendor_stock']}
        kinds = {}
        for v in d.json('npc_vendors.json')['npc_vendors']:
            kinds.setdefault(v['creature_id'], v['vendor_type'])

        def vendor(cid):
            e = {'type': kinds[cid]}
            s = stock.get(cid)
            if s:
                e['stock'] = status(s.get('provenance'))
                if s.get('name'):
                    e['name'] = s['name']
            # Retail stock items Bezgelor's vendor does not sell.
            r = retail_of(d, cid) or {}
            if r.get('stock'):
                have = {i['item_id'] for i in (s or {}).get('items', [])}
                missing = [i for i in r['stock'] if i not in have]
                if missing:
                    e['stockMissing'] = missing
                    e['stock'] = 'missing' if len(missing) == len(r['stock']) else 'partial'
            return e
        for cat, pick in (('trainers', lambda t: TRAINER in t), ('services', lambda t: t in SERVICE),
                          ('vendors', lambda t: TRAINER not in t and t not in SERVICE)):
            self.creatures([c for c, t in kinds.items() if pick(t)], cat, vendor)
        self.world_bosses()
        self.events()
        self.challenges()
        self.lore()
        self.travel()
        self.dungeons()
        self.paths()

    def world_bosses(self):
        for wb in self.data.json(os.path.join('instances', 'world-bosses.json'))['instances']:
            enc = (wb.get('encounters') or [{}])[0]
            c = (enc.get('creatures') or [{}])[0]
            cid = c.get('creature_id') or (enc.get('creature_id') or {}).get('normal')
            spot = spots(self.data, cid)
            top = next(iter(sorted(spot)), None) or self.data.top.get((wb.get('zone_ids') or [0])[0])
            world, _, at = spot.get(top, (wb['world_id'], 0, None))
            e = {'id': cid, 'slug': wb['slug'], 'name': wb['name'], 'status': self.creature_status(cid)}
            if at:
                e['at'] = at
            if c.get('difficulty'):
                e['rank'] = c['difficulty']
            if c.get('level'):
                e['level'] = c['level']
            if wb.get('public_event_ids'):
                e['event'] = wb['public_event_ids'][0]
            r = retail_of(self.data, cid)
            if r:
                e['retail'] = r
            self.add(top, 'worldBosses', e, world)

    def events(self):
        client = {r['ID']: r for r in self.data.ctable('public_events.json')}
        for f in ('public_event_open_world.json', 'public_event_definitions.json'):
            for ev in self.data.json(f)['events']:
                c = client.get(ev['id'], {})
                world = c.get('worldId')
                top = self.data.top.get(c.get('worldZoneId')) or self.nearest_zone(world, ev.get('anchor'))
                e = {'id': ev['id'], 'name': ev['name'], 'status': status(ev.get('provenance')), 'prov': ev.get('provenance')}
                if ev.get('anchor'):
                    e['at'] = pin(ev['anchor'])
                self.add(top, 'events', e, world)

    def nearest_zone(self, world, pos):
        """The top zone of the creature spawn nearest `pos` in `world` (for things placed without a zone)."""
        if not world or not pos:
            return None
        best = None
        for lst in self.data.spawns.values():
            for w, top, p in lst:
                if w == world and top:
                    d = (p[0] - pos[0]) ** 2 + (p[2] - pos[2]) ** 2
                    if best is None or d < best[0]:
                        best = (d, top)
        return best and best[1]

    def placed(self, wl, zone_id=0):
        """(world, top zone, pin) for a WorldLocation2, the zone from the row or else the nearest spawn."""
        loc = self.data.location(wl)
        if not loc:
            return None, self.data.top.get(zone_id), None
        world, top, pos = loc
        top = self.data.top.get(zone_id) or top or self.nearest_zone(world, pos)
        return world, top, pin(pos)

    def challenges(self):
        for c in self.data.ctable('challenges.json'):
            # A challenge with no name in the client is cut content (19 of them); the guide could only call it
            # "Challenge <id>".
            if c.get('localizedTextIdName') not in self.data.has_text:
                continue
            wl = c.get('worldLocation2IdStartLocation') or c.get('worldLocation2IdIndicator')
            world, top, at = self.placed(wl, c.get('worldZoneId'))
            ok = c['challengeTypeEnum'] in CHALLENGE_TYPES and not (
                c['challengeTypeEnum'] == 5 and not c.get('targetGroupIdRewardPane'))
            e = {'id': c['ID'], 'type': c['challengeTypeEnum'], 'status': 'implemented' if ok else 'missing'}
            if c.get('localizedTextIdName'):
                e['text'] = c['localizedTextIdName']
            if at:
                e['at'] = at
            self.add(top, 'challenges', e, world)

    def lore(self):
        """Datacubes, journals and tales: implemented when a spawned creature hands out the cube."""
        givers = collections.defaultdict(list)
        for r in self.data.ctable('creature_datacubes.json'):
            givers[r['datacubeId']].append(r['ID'])
        for r in self.data.ctable('Datacube.json'):
            world, top, at = self.placed(r['worldLocation2Id'], r['worldZoneId'])
            spawned = any(cid in self.data.placed for cid in givers.get(r['ID'], []))
            e = {'id': r['ID'], 'type': r['datacubeTypeEnum'], 'status': 'implemented' if spawned else 'missing'}
            if r.get('localizedTextIdTitle'):
                e['text'] = r['localizedTextIdTitle']
            if at:
                e['at'] = at
            self.add(top, 'lore', e, world)

    def travel(self):
        for r in self.data.ctable('TaxiNode.json'):
            world, top, at = self.placed(r['worldLocation2Id'])
            if at:
                e = {'id': r['ID'], 'at': at, 'status': 'implemented'}
                if r.get('localizedTextId'):
                    e['text'] = r['localizedTextId']
                self.add(top, 'taxis', e, world)
        for r in self.data.ctable('quest_hubs.json'):
            world, top, at = self.placed(r['worldLocation2Id'])
            if at:
                rating = self.data.rated.get(top, {}).get('level')
                e = {'id': r['ID'], 'at': at, 'rating': rating}
                if r.get('localizedTextIdName'):
                    e['text'] = r['localizedTextIdName']
                self.add(top, 'hubs', e, world)
        for t in self.data.json('eldan_teleporters.json')['teleporters']:
            f = t['from']
            top = self.data.top.get(f.get('zone_id')) or self.nearest_zone(f['world_id'], f['position'])
            e = {'id': t['id'], 'name': t['name'], 'at': pin(f['position']), 'to': {'world': t['to']['world_id'],
                 'at': pin(t['to']['position'])}, 'status': status(t.get('provenance')), 'prov': t.get('provenance')}
            self.add(top, 'teleporters', e, f['world_id'])

    def paths(self):
        """Path missions, by the path that has them, with Bezgelor's status per mission."""
        t = self.data.json('path_mission_targets.json')
        dc = set(t['datacube_creatures'].values())
        exp = set(t['experimentation_creatures'].values())
        zone_of = {r['ID']: r['worldZoneId'] for r in self.data.ctable('path_episodes.json')}
        for r in self.data.ctable('path_missions.json'):
            if r['localizedTextIdName'] not in self.data.has_text:
                continue  # no name in the client: cut content, as with challenges
            mid, kind = r['ID'], r['pathMissionTypeEnum']
            world, top, at = self.placed(r['worldLocation2Id00'], zone_of.get(r['pathEpisodeId']))
            e = {'id': mid, 'type': kind, 'text': r['localizedTextIdName']}
            if r['localizedTextIdSummary'] in self.data.has_text:
                e['sum'] = r['localizedTextIdSummary']  # what to do, in the game's words
            if r['pathMissionFactionEnum']:
                e['faction'] = r['pathMissionFactionEnum']  # 1 Exile, 2 Dominion
            if at:
                e['at'] = at
            # A pin for each of the mission's other locations in the same world.
            more = []
            for col in ('worldLocation2Id01', 'worldLocation2Id02', 'worldLocation2Id03'):
                loc = self.data.location(r[col]) if r[col] else None
                if loc and loc[0] == world and pin(loc[2]) not in more and pin(loc[2]) != at:
                    more.append(pin(loc[2]))
            if more:
                e['more'] = more

            def who(cids, counts=None):
                """Creatures as {id, name text id, count}: numbers only, the client names them."""
                return [[c, self.data.creature_text.get(c, 0)] + ([counts[i]] if counts else []) for i, c in enumerate(cids)]
            # ponytail: Bezgelor drives every mission type (BezgelorWorld.Path.*); the status says whether its target
            # data is there: holdout waves, a soldier mission's beacons and tool, a scan's creatures (and whether
            # any is spawned), a datacube's or experiment's creature. The other types run from the client's tables.
            if kind == 0:
                h = t['holdouts'].get(str(mid))
                e['status'] = 'implemented' if h else 'missing'
                if h:
                    # What a holdout throws at you: each wave's creatures and counts, and its boss.
                    e['waves'] = [who([c for c, _ in w['spawns']], [n for _, n in w['spawns']]) for w in h.get('waves', [])]
                    if h.get('boss'):
                        e['boss'] = who(h['boss'])
            elif kind in (4, 5, 6, 7):
                m = t['soldier_missions'].get(str(mid))
                e['status'] = status(m.get('provenance')) if m else 'missing'
                if m:
                    e['prov'] = m.get('provenance')
                    if m.get('beacons'):
                        e['beacons'] = who(m['beacons'])
                    if m.get('spell'):
                        e['tool'] = m['spell']
            elif kind in (2, 14, 20, 23):
                m = t['scans'].get(str(mid))
                if not (m and m.get('creatures')):
                    e['status'] = 'missing'
                else:
                    e['scan'] = who(m['creatures'])
                    e['prov'] = m.get('provenance')
                    e['status'] = status(e['prov']) if any(c in self.data.placed for c in m['creatures']) else 'partial'
            elif kind == 22:
                e['status'] = 'implemented' if r['objectId'] in exp else 'missing'
            elif kind == 24:
                e['status'] = 'implemented' if r['objectId'] in dc else 'missing'
            else:
                e['status'] = 'implemented'
            self.add(top, PATHS[r['pathTypeEnum']], e, world)

    def dungeons(self):
        idir = os.path.join(self.data.dir, 'instances')
        ratings = self.data.guess['instances']
        for f in sorted(os.listdir(idir)):
            doc = load(os.path.join(idir, f))
            if f == 'world-bosses.json' or not isinstance(doc, dict) or 'slug' not in doc:
                continue
            slug = doc['slug']
            inst = {'slug': slug, 'name': doc['name'], 'kind': doc.get('kind'), 'world': doc.get('world_id'),
                    'rating': (ratings.get(slug) or {}).get('level'), 'bosses': []}
            lvl = doc.get('level') or {}
            if lvl.get('normal_creature_level'):
                inst['level'] = lvl['normal_creature_level']
            for enc in doc.get('encounters') or []:
                ids = enc.get('creature_id')
                ids = ids if isinstance(ids, dict) else {'normal': ids} if ids else {}
                cid = ids.get('normal')
                script = enc.get('script') or {}
                b = {'key': enc['id'], 'name': enc['name'], 'role': enc.get('role'),
                     'ids': {k: v for k, v in ids.items() if isinstance(v, int)},
                     'abilities': [a['spell4_id'] for a in enc.get('abilities') or [] if a.get('spell4_id')],
                     'status': {'scripted': 'implemented' if script else 'missing'}}
                prov = enc.get('provenance') or script.get('provenance')
                if prov:
                    b['prov'] = prov
                if cid:
                    b['status'].update(self.creature_status(cid, spawned=False))  # the instance places its bosses
                    r = retail_of(self.data, cid)
                    if r:
                        b['retail'] = r
                b['adds'] = sorted({(a.get('creature_id') or {}).get('normal') if isinstance(a.get('creature_id'), dict)
                                    else a.get('creature_id') for a in enc.get('adds') or []} - {None})
                inst['bosses'].append(b)
            self.instances[slug] = inst
            for en in doc.get('entrances') or []:
                if en.get('kind') == 'start' or en.get('world_id') == doc.get('world_id') or not en.get('position'):
                    continue
                world = en.get('world_id')
                top = self.nearest_zone(world, en['position'])
                self.add(top, 'entrances', {'slug': slug, 'name': doc['name'], 'at': pin(en['position'])}, world)


# -- Lua output ------------------------------------------------------------------------------------------------------

def lua(v, ind=''):
    if v is None:
        return 'nil'
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, str):
        return '"' + v.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n') + '"'
    if isinstance(v, list):
        if all(not isinstance(x, (dict, list)) for x in v):
            return '{ ' + ', '.join(lua(x) for x in v) + ' }' if v else '{}'
        inner = ind + '\t'
        return '{\n' + ''.join(inner + lua(x, inner) + ',\n' for x in v) + ind + '}'
    if isinstance(v, dict):
        items = [(k, x) for k, x in sorted(v.items(), key=lambda kv: str(kv[0])) if x is not None]
        if not items:
            return '{}'
        flat = all(not isinstance(x, (dict, list)) or (isinstance(x, list) and all(not isinstance(y, (dict, list)) for y in x))
                   for _, x in items)
        keys = [('[%d]' % k if isinstance(k, int) else k) + ' = ' + lua(x, ind + '\t') for k, x in items]
        if flat and sum(len(s) for s in keys) < 110:
            return '{ ' + ', '.join(keys) + ' }'
        inner = ind + '\t'
        return '{\n' + ''.join(inner + s + ',\n' for s in keys) + ind + '}'
    raise TypeError(type(v))


HEAD = '-- Generated by tools/guide/build.py from Bezgelor %s. Do not edit: run the tool.\n'


def files(guide):
    d = guide.data
    by_cont = collections.defaultdict(dict)
    for top, z in guide.zones.items():
        by_cont[d.continent_of_zone.get(top, 0)][top] = z
    out = {}
    for cont, zones in sorted(by_cont.items()):
        for z in zones.values():
            z['continent'] = cont
        out['Continent%d.lua' % cont] = (HEAD % d.commit + 'local D = EldanUI_GuideData\n'
                                         + ''.join('D.zones[%d] = %s\n' % (top, lua(zones[top])) for top in sorted(zones)))
    out['Instances.lua'] = (HEAD % d.commit + 'local D = EldanUI_GuideData\n'
                            + ''.join('D.instances[%s] = %s\n' % (lua(s), lua(guide.instances[s])) for s in sorted(guide.instances)))
    # The client gives the zone you stand in (a sub-zone too); the guide keys its zones by the top zone.
    tops = {k: v for k, v in d.top.items() if v in guide.zones}
    index = {'bezgelor': d.commit, 'retail': bool(d.retail),
             'continents': {c: sorted(z) for c, z in by_cont.items()},
             'files': ['Continent%d.lua' % c for c in sorted(by_cont)] + ['Instances.lua']}
    out['Index.lua'] = (HEAD % d.commit + 'EldanUI_GuideData = EldanUI_GuideData or {}\nlocal D = EldanUI_GuideData\n'
                        'D.zones, D.instances = D.zones or {}, D.instances or {}\nD.index = ' + lua(index) + '\n'
                        'D.top = {' + ', '.join('[%d] = %d' % kv for kv in sorted(tops.items())) + '}\n')
    # ponytail: every data file loads at login (about 0.5 MB of Lua); load one continent at a time if that shows.
    out['../toc.xml'] = ('<?xml version="1.0" encoding="UTF-8"?>\n<!-- Generated by tools/guide/build.py. -->\n'
                         '<Addon Name="EldanUI_Guide" Version="0.1.0" APIVersion="16" Author="Eldan UI" '
                         'Description="Eldan UI adventure guide: what each zone, dungeon and raid holds, and what Bezgelor has built of it.">\n'
                         + ''.join('    <Script Name="Data/%s"/>\n' % f for f in ['Index.lua'] + index['files'])
                         + '    <Script Name="Guide.lua"/>\n    <Script Name="Window.lua"/>\n    <Script Name="Pins.lua"/>\n</Addon>\n')
    return out


def summary(guide):
    cats = collections.Counter()
    st = collections.Counter()
    for z in guide.zones.values():
        for k, v in z.items():
            if isinstance(v, list):
                cats[k] += len(v)
                for e in v:
                    s = e.get('status')
                    for x in (s.values() if isinstance(s, dict) else [s]):
                        st[(k, x)] += 1
    print('zones %d, instances %d (%d bosses)' % (len(guide.zones), len(guide.instances),
                                                   sum(len(i['bosses']) for i in guide.instances.values())))
    for k, n in sorted(cats.items()):
        named = guide.names[(k, True)]
        print('  %-12s %5d  named %5d  status %s' % (k, n, named,
              ', '.join('%s %d' % (s, c) for (kk, s), c in sorted(st.items(), key=str) if kk == k)))
    lost = {k[1]: n for k, n in guide.names.items() if k[0] == 'nozone'}
    if lost:
        print('  no zone (left out): %s' % lost)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--bezgelor', default=os.environ.get('BEZGELOR_DIR'),
                    help='a Bezgelor checkout (with its ground-truth facts built); or set BEZGELOR_DIR')
    ap.add_argument('--check', action='store_true')
    a = ap.parse_args()
    if not a.bezgelor:
        ap.error('give --bezgelor DIR or set BEZGELOR_DIR')
    client = os.environ.get('BEZGELOR_DATA_DIR') or os.path.expanduser('~/.local/share/bezgelor/data')
    guide = Guide(Data(a.bezgelor, client))
    guide.build()
    out = files(guide)
    if a.check:
        stale = [n for n, text in out.items()
                 if not os.path.exists(os.path.join(OUT, n)) or open(os.path.join(OUT, n), encoding='utf-8').read() != text]
        extra = sorted(set(os.listdir(OUT)) - {n for n in out if '/' not in n}) if os.path.isdir(OUT) else []
        if stale or extra:
            print('out of date: %s' % ', '.join(stale + extra))
            return 1
        print('up to date')
        return 0
    os.makedirs(OUT, exist_ok=True)
    for n in sorted(set(os.listdir(OUT)) - {n for n in out if '/' not in n}):
        os.remove(os.path.join(OUT, n))
    for n, text in out.items():
        with open(os.path.join(OUT, n), 'w', encoding='utf-8') as f:
            f.write(text)
    summary(guide)
    return 0


if __name__ == '__main__':
    sys.exit(main())
