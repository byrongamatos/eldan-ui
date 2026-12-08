"""The levelling tools (tools/levelling) on a small made-up zone: no client data, every number invented here.

    python3 -I -m unittest discover -s tests/levelling_tools

Each test names the input that makes it fail.
"""
import argparse
import contextlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import unittest.mock

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, '..', '..')
sys.path.insert(0, os.path.join(HERE, '..', '..', 'tools', 'levelling'))
import build  # noqa: E402
import check  # noqa: E402
import diff  # noqa: E402
import recording  # noqa: E402
import status  # noqa: E402
from data import Data  # noqa: E402

W, W2 = 100, 200  # the zone's world, and the next zone's
SAME = lambda c, b: False  # noqa: E731  (status.py's history: every evidence commit at --bez or after it)


def quest(qid, faction=0, pre=(), anyof=False, objectives=(), level=3, zone=5, needs=0):
    q = {'ID': qid, 'questPlayerFactionEnum': faction, 'preq_flags': 1 if anyof else 0, 'conLevel': level,
         'preq_level': needs,
         'worldZoneId': zone, 'localizedTextIdTitle': 9000 + qid, 'subMissionPathType': 4294967295}
    for k, p in zip(('preq_quest0', 'preq_quest01', 'preq_quest02'), list(pre) + [0, 0, 0]):
        q[k] = p
    for k, o in zip(('objective0', 'objective01', 'objective02', 'objective03', 'objective04', 'objective05'),
                    list(objectives) + [0] * 6):
        q[k] = o
    return q


def objective(oid, kind, data, loc=0):
    o = {'ID': oid, 'type': kind, 'data': data, 'count': 1}
    for i in range(4):
        o['worldLocationsIdIndicator%02d' % i] = loc if i == 0 else 0
    return o


def creature(cid, given=(), received=()):
    c = {'ID': cid}
    for i in range(25):
        c['questIdGiven%02d' % i] = given[i] if i < len(given) else 0
        c['questIdReceive%02d' % i] = received[i] if i < len(received) else 0
    return c


def fixture(root):
    """A zone: quest 1 (giver 10, an objective at location 500, receiver 11 in the next world), quest 2 needs 1
    (two objectives 10 m apart, one 100 m further), quest 3 needs 1 or 9, quest 4 is the other faction's."""
    client = os.path.join(root, 'client')
    data = os.path.join(root, 'bez', 'apps', 'bezgelor_data', 'priv', 'data')
    os.makedirs(client)
    os.makedirs(data)

    def put(d, name, obj):
        with open(os.path.join(d, name), 'w') as f:
            json.dump(obj, f)
    put(client, 'quests.json', {'quest2': [quest(1, objectives=[101]), quest(2, pre=[1], objectives=[201, 202, 203], needs=2),
                                           quest(3, pre=[1, 9], anyof=True), quest(4, faction=1), quest(9),
                                           quest(6, objectives=[0, 601]), quest(8, needs=1)]})
    put(client, 'quest_objectives.json', {'o': [dict(objective(101, 12, 20, loc=500), localizedTextIdFull=8101,
                                                     localizedTextIdShort=8102), dict(objective(201, 2, 21), localizedTextIdFull=8201),
                                                objective(202, 2, 22), objective(203, 2, 23),
                                                objective(601, 2, 21)]})
    loc = lambda lid, x, z: {'ID': lid, 'worldId': W, 'position0': x, 'position1': 0.0, 'position2': z}  # noqa: E731
    put(client, 'world_locations.json', {'l': [loc(500, 50.0, 50.0), loc(501, 60.0, 60.0), loc(502, 5000.0, 5000.0),
                                               dict(loc(503, 60.0, 60.0), worldId=W2)]})
    # Public events: 30 near the zone's steps, 31 too far, 32 a stage of 30 (a child), 33 in another world, 34 a live
    # (holiday) event's, 35 a sub-event (type 11), 36 in this world but its location in another (503), 37 one for
    # level 47 near the steps.
    event = lambda eid, lid, parent=0, world=W, live=0, kind=0, level=0: {  # noqa: E731
        'ID': eid, 'worldId': world, 'worldLocation2Id': lid, 'publicEventIdParent': parent, 'localizedTextIdName': 9030,
        'liveEventIdLifetime': live, 'publicEventTypeEnum': kind, 'minPlayerLevel': level}
    put(client, 'public_events.json', {'p': [event(30, 501), event(31, 502), event(32, 501, parent=30),
                                             event(33, 501, world=W2), event(34, 501, live=14), event(35, 501, kind=11),
                                             event(36, 503), event(37, 501, level=47)]})
    put(client, 'TargetGroup.json', {'t': []})
    put(client, 'path_missions.json', {'p': []})
    put(client, 'texts.json', {'texts': {'9030': 'Made Up Happening', '9001': 'Made Up Title One', '9002': 'Made Up Title Two', '7010': 'Corporal Nobody',
                                         '8101': 'Find the made up crate', '8102': 'Open the crate', '8201': 'Dig',
                                         '1': 'Cancel'}})
    put(client, 'path_episodes.json', {'e': []})
    put(client, 'creatures.json', {'c': [{'id': 10, 'name_text_id': 7010}]})
    put(client, 'creatures_part1.json', {'c': [creature(10, given=[1, 2, 3, 4, 9, 6]), creature(11, received=[1]),
                                               creature(12, received=[2, 3, 4, 9])]})
    for n in (2, 3, 4):
        put(client, 'creatures_part%d.json' % n, {'c': []})
    spawn = lambda cid, x, z: {'creature_id': cid, 'position': [x, 0.0, z]}  # noqa: E731
    put(data, 'creature_spawns.json', {'zone_spawns': [
        {'world_id': W, 'creature_spawns': [spawn(10, 0, 0), spawn(12, 5, 5), spawn(21, 100, 100),
                                            spawn(22, 110, 100), spawn(23, 210, 100)]},
        {'world_id': W2, 'creature_spawns': [spawn(11, 900, 900)]}]})
    put(data, 'designed_spawns.json', {'spawns': []})
    put(data, 'quest_starter_drops.json', {'drops': []})
    return Data(client, os.path.join(root, 'bez'))


def day_one_report():
    """A bot run's report as Bezgelor's day-one bot writes it (test/support/day_one/report.ex, to_map/1; the keys and
    the quest entries of a real run's report, the values made up): no commit anywhere, and a quest is completed when
    it has completed_ms. Quest 1 is only achieved, as the real runs that stopped early; quest 2 is handed in."""
    return {'result': 'stopped', 'runtime_s': 135.0, 'started_at': '2026-01-01T00:00:00Z',
            'character': {'class': 1, 'deaths': 0, 'faction': 167, 'id': 1, 'level': 2, 'world': W},
            'config': {'bot': 'v2', 'class': 1, 'faction': 167, 'faction_name': 'Exile', 'mode': 'strict'},
            'quests': [
                {'id': 1, 'title': None, 'level': None, 'accepted_ms': 1000,
                 'events': [{'event': 'accepted', 'at_ms': 1000, 'at_s': 1.0},
                            {'event': 'achieved', 'at_ms': 2000, 'at_s': 2.0}]},
                {'id': 2, 'title': 'Test quest two', 'level': 3, 'accepted_ms': 3000, 'completed_ms': 9000,
                 'duration_s': 6.0, 'events': [{'event': 'accepted', 'at_ms': 3000, 'at_s': 3.0},
                                               {'event': 'achieved', 'at_ms': 8000, 'at_s': 8.0},
                                               {'event': 'completed', 'at_ms': 9000, 'at_s': 9.0}]}],
            'blockers': [], 'fights': [], 'levels': [], 'worlds': [], 'paths': {'episodes': [], 'missions': []}}


def step(k, q=None, **kw):
    s = {'k': k, 'w': W, 'src': 'derived', 'ok': 'untested'}
    if q is not None:
        s['q'] = q
    s.update(kw)
    return s


GOOD = [step('accept', 1, npc=10, at=[0, 0, 0], ql=3), step('obj', 1, obj=0, at=[50, 0, 50]),
        step('accept', 2, npc=10, at=[0, 0, 0], pre=[1], ql=3, ml=2), step('obj', 2, objs=[0, 1, 2], at=[100, 0, 100]),
        step('turnin', 2, npc=12, at=[5, 0, 5])]


class Tools(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp()
        cls.d = fixture(cls.tmp)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp)

    def errors(self, steps, faction='exile'):
        return check.check_band(self.d, faction, [{'_file': 'zone.json', 'steps': steps}])[0]

    def assertError(self, steps, text):
        errs = self.errors(steps)
        self.assertTrue(any(text in e for e in errs), 'expected %r in %r' % (text, errs))

    # check.py --------------------------------------------------------------------------------------------------

    def test_a_clean_route_passes(self):
        self.assertEqual(self.errors(GOOD), [])

    def test_a_quest_of_the_other_faction_fails(self):
        self.assertError(GOOD + [step('accept', 4, npc=10, at=[0, 0, 0])], 'other faction')

    def test_a_quest_before_the_one_it_needs_fails(self):
        self.assertError([GOOD[2], GOOD[0]], 'comes before 1')

    def test_one_of_several_prerequisites_is_enough(self):
        self.assertEqual(self.errors(GOOD[:2] + [step('accept', 3, npc=10, at=[0, 0, 0], pre=[1, 9], pany=1,
                                                      ql=3),
                                                 step('accept', 9, npc=10, at=[0, 0, 0], ql=3)]), [])

    def test_pre_that_differs_from_the_client_fails(self):
        self.assertError(GOOD[:2] + [step('accept', 2, npc=10, at=[0, 0, 0])], 'pre/pany')

    def test_an_accept_with_no_position_fails(self):
        self.assertError([step('accept', 1, npc=10)], 'needs a position')

    def test_an_npc_with_no_spawn_in_that_world_fails(self):
        self.assertError([step('accept', 1, npc=11, at=[0, 0, 0])], 'no spawn in world')

    def test_a_broken_step_does_not_ship(self):
        self.assertError([dict(GOOD[0], ok='broken:K1')], 'broken (K1)')

    def test_text_in_a_route_fails(self):
        self.assertError([dict(GOOD[0], name='Corporal Nobody')], "field 'name'")
        self.assertError([dict(GOOD[0], q='Some Words Here')], 'q must be a number')
        self.assertError([dict(GOOD[0], race=['Humans'])], 'race holds')

    def test_a_position_that_is_not_x_y_z_fails(self):
        self.assertError([dict(GOOD[0], at=[4126, -5246])], 'at must be x, y, z')
        self.assertError([dict(GOOD[0], at=[1, 2, 3, 4])], 'at must be x, y, z')

    def test_a_top_level_field_not_in_its_form_fails(self):
        head = {'faction': 'exile', 'band': '1-15', 'zone': 5, 'w': W, 'v': 1, 'bez': 'abcdef12', 'race': ['Human'],
                'made': 'draft exile zone --world 100 --band 1-15', 'tuned': 'quest 2 moved after quest 1', 'steps': []}
        self.assertEqual(check.check_head(head), [])
        for bad, text in ((dict(head, title='Made Up Words'), "'title'"), (dict(head, made='Made Up Words, by hand'), 'made'),
                          (dict(head, faction='exiles'), 'faction'), (dict(head, band='1 to 15'), 'band'),
                          (dict(head, zone='Northern Wilds'), 'zone must be a number'), (dict(head, race=['Humans']), 'race'),
                          (dict(head, bez='HEAD'), 'bez'), ({k: v for k, v in head.items() if k != 'band'}, 'band is missing')):
            errs = check.check_head(bad)
            self.assertTrue(any(text in e for e in errs), 'expected %r in %r' % (text, errs))

    def test_a_note_holding_the_games_words_fails(self):
        words = self.d.words(GOOD)
        # an objective's texts, but not 'dig' (shorter than 4 letters) nor 'cancel' (not about these steps)
        self.assertEqual(words, {'made up title one', 'made up title two', 'corporal nobody', 'find the made up crate',
                                 'open the crate'})
        head = {'faction': 'exile', 'band': '1-15', 'steps': [], 'tuned': 'quest 2 hands in at world 200',
                'made': 'draft exile zone --world 100'}
        self.assertEqual(check.check_head(head, words), [])
        for bad, text in ((dict(head, tuned='Made Up Title One hands in early'), 'tuned holds'),
                          (dict(head, tuned='ask corporal nobody'), 'tuned holds'),
                          (dict(head, made='draft made up title two'), 'made holds'),
                          (dict(head, tuned=['quest 2']), 'tuned must be a string'),
                          (dict(head, zone=True), 'zone must be a number'), (dict(head, v=1.5), 'v must be a number')):
            errs = check.check_head(bad, words)
            self.assertTrue(any(text in e for e in errs), 'expected %r in %r' % (text, errs))

    def test_check_refuses_a_bad_top_level_field_from_the_command(self):
        routes = os.path.join(self.tmp, 'hd-routes')
        os.makedirs(os.path.join(routes, 'exile'))
        with open(os.path.join(routes, 'exile', '01-zone.json'), 'w') as f:
            f.write(build.dump({'faction': 'exile', 'band': '1-15', 'steps': GOOD[:2], 'tuned': 'Made Up Title One'}))
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(check.main([], self.d, routes), 1)
        self.assertIn('01-zone.json: tuned holds', out.getvalue())

    def test_a_status_in_no_known_form_fails(self):
        self.assertError([dict(GOOD[0], ok='works')], 'status')
        self.assertError([dict(GOOD[0], ok='client@abcdef12')], 'recording')

    def test_an_objective_keeps_its_slot_index_after_an_empty_slot(self):
        # quest 6: slot 0 empty, its one objective in slot 1 (the client's index 1)
        steps = build.draft(self.d, self.args(quests=[6]))['steps']
        self.assertEqual([s.get('obj') for s in steps if s['k'] == 'obj'], [1])
        self.assertError([step('accept', 6, npc=10, at=[0, 0, 0], ql=3), step('obj', 6, obj=0, at=[100, 0, 100])],
                         'no objective 0 (its slots: 1)')
        self.assertEqual(self.errors([step('accept', 6, npc=10, at=[0, 0, 0], ql=3, opt=1),
                                      step('obj', 6, obj=1, at=[100, 0, 100])]), [])

    def test_a_quest_with_no_accept_step_gets_its_title_on_its_first_step(self):
        # quest 6 without its giver (the game pushes it, as in the New Player Experience): its first step is an objective
        self.addCleanup(self.d.givers.__setitem__, 6, self.d.givers[6])  # the data is shared by the class's tests
        self.d.givers[6] = []
        first = build.draft(self.d, self.args(quests=[6]))['steps'][0]
        self.assertEqual((first['k'], first.get('t')), ('obj', 9006))

    def test_an_objective_the_quest_does_not_have_fails(self):
        self.assertError([GOOD[0], step('obj', 1, obj=3, at=[50, 0, 50])], 'no objective 3')

    def test_a_level_gate_below_a_quest_after_it_fails(self):
        self.assertError(GOOD[:2] + [step('level', lv=1)] + GOOD[2:], 'quest 2 needs level 2, after a level gate of 1')
        self.assertEqual(self.errors(GOOD[:2] + [step('level', lv=2)] + GOOD[2:]), [])

    def test_a_level_gate_lower_than_the_one_before_fails(self):
        self.assertError([step('level', lv=5), step('level', lv=4)], 'level gate 4')

    def band(self, steps, bez='cccccccc', behind=None):
        """check_band on one part whose route was measured at `bez`, the checkout's history faked by `behind`."""
        real = self.d.behind
        self.d.behind = behind or (lambda a, b: None)
        try:
            return check.check_band(self.d, 'exile', [{'_file': 'zone.json', 'bez': bez, 'steps': steps}])
        finally:
            self.d.behind = real

    def test_a_status_measured_before_the_routes_bez_fails(self):
        errs, _ = self.band([dict(GOOD[0], ok='sweep@aaaaaaa1')], behind=lambda a, b: a == 'aaaaaaa1')
        self.assertTrue(any('without the route' in e for e in errs), errs)
        errs, _ = self.band([dict(GOOD[0], ok='sweep@cccccccc')], behind=lambda a, b: False)  # re-measured
        self.assertEqual(errs, [])

    def test_a_fix_is_its_commit_after_its_pull_request_never_a_card(self):
        for fix in ('#900@abcdef1', 'abcdef1'):
            self.assertEqual(self.band([dict(GOOD[0], fix=fix)])[0], [])
        for fix in ('K4', '#900', 'abc', '1', '#900@abc', '#@abcdef1', '#900abcdef1', 'abcdef1 then', 'fix abcdef1'):
            errs, _ = self.band([dict(GOOD[0], fix=fix)])
            self.assertTrue(any('fix %r is not' % fix in e for e in errs), errs)

    def test_a_cited_status_is_listed_once_and_only_for_a_commit_the_checkout_lacks(self):
        cited = [dict(GOOD[0], ok='cited:run@aaaaaaa1'), dict(GOOD[2], ok='cited:sweep@aaaaaaa2')]
        errs, warns = self.band(cited, behind=lambda a, b: None)  # the checkout has neither: citations
        self.assertEqual(errs, [])
        self.assertEqual(len(warns), 1, warns)  # one warning for both, naming their quests, not one per commit
        self.assertIn('cited status only', warns[0])
        self.assertIn(': 1, 2;', warns[0])
        for old in (True, False):  # the checkout has the commit, older or not: not a citation
            errs, _ = self.band(cited[:1], behind=lambda a, b, old=old: old)
            self.assertTrue(any('cites a commit the Bezgelor checkout has' in e for e in errs), errs)
        for ok in ('cited:client@aaaaaaa1', 'foo:run@aaaaaaa1', 'cited:aaaaaaa1'):  # no walk is cited; no other prefix
            errs, _ = self.band([dict(GOOD[0], ok=ok, rec='r1')])
            self.assertTrue(any('status %r is not' % ok in e for e in errs), errs)

    def test_status_takes_new_evidence_over_a_cited_status(self):
        src = {'bez': 'eeeeeee1', 'v': 1, 'steps': [dict(GOOD[0], ok='cited:run@aaaaaaa1')]}
        out = status.update(src, {1: ('sweep@eeeeeee1', None)}, {}, set(), 'eeeeeee1')
        self.assertEqual((src['steps'][0]['ok'], out), ('sweep@eeeeeee1', ['quest 1: cited:run@aaaaaaa1 -> sweep@eeeeeee1']))
        src['steps'][0].update(ok='cited:run@aaaaaaa1', fix='#900@fffffff1')
        self.assertEqual(status.update(src, {}, {}, {1}, 'eeeeeee1', lambda a, b: True)[0],
                         'quest 1: cited:run@aaaaaaa1 -> untested (regression: it failed the sweep)')
        self.assertEqual(src['steps'][0]['fix'], '#900@fffffff1')  # not shown working: a fix it needs stays

    def test_a_status_commit_the_checkout_does_not_have_warns_once(self):
        errs, warns = self.band([dict(GOOD[0], ok='run@dddddddd'), dict(GOOD[1], ok='run@dddddddd')])
        self.assertEqual(errs, [])
        self.assertEqual([w for w in warns if 'dddddddd' in w and '2 steps' in w].__len__(), 1, warns)

    def test_data_trims_empty_slots_at_the_end_and_needs_no_level_1(self):
        self.assertEqual(len(self.d.objectives_of(1)), 1)  # objective0 only; the five empty slots after it go
        self.assertEqual([o and o['ID'] for o in self.d.objectives_of(6)], [None, 601])  # a leading one stays
        self.assertEqual((self.d.levels(8), self.d.levels(2)), ({'ql': 3}, {'ql': 3, 'ml': 2}))  # preq_level 1: no ml

    def test_data_has_no_default_bezgelor_checkout(self):
        env = {k: v for k, v in os.environ.items() if k != 'BEZGELOR_DIR'}
        with unittest.mock.patch.dict(os.environ, env, clear=True):
            with self.assertRaises(SystemExit) as e:
                Data(self.d.client)
        self.assertIn('BEZGELOR_DIR', str(e.exception))

    def test_behind_reads_the_git_history(self):
        repo = os.path.join(self.tmp, 'git')
        os.makedirs(repo)
        git = lambda *a: subprocess.run(['git', '-C', repo, '-c', 'user.name=t', '-c', 'user.email=t@t'] + list(a),  # noqa: E731
                                        capture_output=True, text=True, check=True).stdout.strip()
        git('init', '-q', '-b', 'main')
        git('commit', '-q', '--allow-empty', '-m', 'one')
        a = git('rev-parse', '--short=8', 'HEAD')
        git('commit', '-q', '--allow-empty', '-m', 'two')
        b = git('rev-parse', '--short=8', 'HEAD')
        git('checkout', '-q', '-b', 'fix', a)
        git('commit', '-q', '--allow-empty', '-m', 'a fix branch that never merged two')
        c = git('rev-parse', '--short=8', 'HEAD')
        d = Data.__new__(Data)
        d.bez, d._behind = repo, {}
        self.assertEqual((d.behind(a, b), d.behind(b, a), d.behind(b, b), d.behind(c, b), d.behind('abcdef99', b)),
                         (True, False, False, True, None))  # older; after; the same; a sibling; unknown

    def test_quest_levels_that_are_not_the_clients_fail(self):
        self.assertError([dict(GOOD[0], ql=4)] + GOOD[1:], 'ql/ml')
        self.assertError(GOOD[:2] + [dict(GOOD[2], ml=None)], 'ql/ml')
        missing = dict(GOOD[2])
        del missing['ml']
        self.assertError(GOOD[:2] + [missing], 'ql/ml')

    def test_an_optional_quest_a_later_quest_needs_fails(self):
        self.assertError([dict(GOOD[0], opt=1)] + GOOD[1:], 'quest 1 is optional but quest 2')
        self.assertEqual(self.errors(GOOD[:2] + [dict(GOOD[2], opt=1)] + GOOD[3:]), [])

    # build.py --------------------------------------------------------------------------------------------------

    def test_build_writes_then_check_is_clean_then_an_edit_is_stale(self):
        routes, out = os.path.join(self.tmp, 'routes'), os.path.join(self.tmp, 'out')
        os.makedirs(os.path.join(routes, 'exile'))
        src = {'faction': 'exile', 'band': '1-15', 'zone': 5, 'w': W, 'bez': 'abcdef12', 'race': ['Human'],
               'steps': GOOD}
        path = os.path.join(routes, 'exile', '01-zone.json')
        with open(path, 'w') as f:
            f.write(build.dump(src))
        toc = os.path.join(out, 'toc.xml')
        self.assertTrue(build.build(root=routes, out=out, toc_path=toc))
        self.assertEqual(build.build(check=True, root=routes, out=out, toc_path=toc), [])
        lua = open(os.path.join(out, 'Exile_01-15.lua')).read()
        self.assertIn('race = { "Human" }', lua)  # the part's race on each step
        self.assertIn('EldanUI_Levelling_Data["exile:1-15"]', lua)
        src['steps'] = GOOD[:2]
        with open(path, 'w') as f:
            f.write(build.dump(src))
        self.assertEqual(build.build(check=True, root=routes, out=out, toc_path=toc), [os.path.relpath(
            os.path.join(out, 'Exile_01-15.lua'), build.ROOT)])
        open(os.path.join(out, 'Old_01-05.lua'), 'w').close()
        self.assertTrue(any('no source' in s for s in build.build(check=True, root=routes, out=out, toc_path=toc)))

    # draft ------------------------------------------------------------------------------------------------------

    def args(self, **kw):
        a = argparse.Namespace(faction='exile', name='zone', world=W, band='1-15', report=None, quests=[1, 2],
                               first=[], zones=[], max_level=0, also_world=[], sweep=None, broken=[],
                               broken_missions=[], paths=False, events=False, broken_events=[], race=[], force=False)
        for k, v in kw.items():
            setattr(a, k, v)
        return a

    def test_draft_steps_in_order_with_objectives_merged_only_when_close(self):
        steps = build.draft(self.d, self.args())['steps']
        self.assertEqual([(s['k'], s['q']) for s in steps],
                         [('accept', 1), ('obj', 1), ('accept', 2), ('obj', 2), ('obj', 2), ('turnin', 2)])
        self.assertEqual(steps[3]['objs'], [0, 1])  # 10 m apart: one step
        self.assertEqual(steps[4]['obj'], 2)  # 100 m further: its own
        self.assertEqual(steps[1]['at'], [50, 0, 50])  # the objective's map location
        self.assertEqual(steps[2]['pre'], [1])
        self.assertEqual((steps[0]['ql'], steps[0].get('ml'), steps[0].get('opt')), (3, None, None))  # 2 needs 1
        self.assertEqual((steps[2]['ql'], steps[2]['ml'], steps[2]['opt']), (3, 2, 1))  # nothing needs 2: a side quest
        self.assertNotIn('ql', steps[3])  # on the quest's first step only

    def test_draft_adds_the_zones_top_level_public_events_only_when_asked(self):
        self.assertNotIn('event', [s['k'] for s in build.draft(self.d, self.args())['steps']])
        out = build.draft(self.d, self.args(events=True, broken_events=['30=K5']))
        ev = [(i, s) for i, s in enumerate(out['steps']) if s['k'] == 'event']
        # not 31 (too far), 32 (a stage), 33 (another world), 34 (a live event's), 35 (a sub-event), 36 (placed elsewhere)
        self.assertEqual([s['e'] for _, s in ev], [30, 37])
        self.assertEqual((ev[0][1].get('ml'), ev[1][1]['ml']), (None, 47))  # 37 kept, offered from level 47
        i, s = ev[0]
        self.assertEqual((s['at'], s['opt'], s['t'], s['ok']), ([60, 0, 60], 1, 9030, 'broken:K5'))
        self.assertEqual(out['steps'][i - 1]['at'], [50, 0, 50])  # after the nearest step
        self.assertIn('--events', out['made'])
        self.assertEqual(build.draft(self.d, self.args(events=True))['steps'][i]['ok'], 'untested')

    def test_an_event_step_needs_a_known_event_and_a_position(self):
        ev = step('event', e=30, at=[60, 0, 60], opt=1)
        self.assertEqual(self.errors(GOOD + [ev]), [])
        self.assertError(GOOD + [dict(ev, e=99)], 'public event 99 is not in the client')
        self.assertError(GOOD + [dict(ev, ml=5)], 'public event 30: ml must be the level the client says it needs (None)')
        boss = step('event', e=37, at=[60, 0, 60], opt=1)
        self.assertError(GOOD + [boss], 'public event 37: ml must be the level the client says it needs (47)')
        self.assertEqual(self.errors(GOOD + [dict(boss, ml=47)]), [])
        self.assertError(GOOD + [{k: v for k, v in ev.items() if k != 'at'}], 'a event step needs a position')
        self.assertIn('made up happening', self.d.words([ev]))  # its name may not go in a note

    def test_draft_finds_a_receiver_in_the_next_world_only_when_asked(self):
        self.assertNotIn('turnin', [s['k'] for s in build.draft(self.d, self.args(quests=[1]))['steps']])
        last = build.draft(self.d, self.args(quests=[1], also_world=[W2]))['steps'][-1]
        self.assertEqual((last['k'], last['w'], last['npc']), ('turnin', W2, 11))

    def test_draft_status_broken_over_sweep_over_run(self):
        report = os.path.join(self.tmp, 'run.json')
        with open(report, 'w') as f:
            json.dump({'commit': 'aaaaaaa1', 'quests': [
                {'id': 1, 'state': 'completed', 'accepted_at_s': 1, 'completed_at_s': 2},
                {'id': 2, 'state': 'completed', 'accepted_at_s': 3, 'completed_at_s': 4}]}, f)
        sweep = os.path.join(self.tmp, 'sweep.json')
        with open(sweep, 'w') as f:
            json.dump({'meta': {'commit': 'bbbbbbb2'}, 'results': [{'quest': 1, 'status': 'pass'}]}, f)
        steps = build.draft(self.d, self.args(quests=[], report=report, sweep=sweep, broken=['2=K9']))['steps']
        ok = {s['q']: s['ok'] for s in steps}
        self.assertEqual(ok, {1: 'sweep@bbbbbbb2', 2: 'broken:K9'})
        steps = build.draft(self.d, self.args(quests=[], report=report))['steps']
        self.assertEqual({s['ok'] for s in steps}, {'run@aaaaaaa1'})

    def test_draft_never_overwrites_a_tuned_source(self):
        routes = os.path.join(self.tmp, 'tuned')
        os.makedirs(os.path.join(routes, 'exile'))
        open(os.path.join(routes, 'exile', 'zone.json'), 'w').close()
        old = build.ROUTES
        build.ROUTES = routes
        try:
            with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
                build.main(['draft', 'exile', 'zone', '--world', str(W), '--band', '1-15', '--quests', '1'])
        finally:
            build.ROUTES = old

    # status.py --------------------------------------------------------------------------------------------------

    def evidence_files(self):
        sweep, report, log = (os.path.join(self.tmp, n) for n in ('st-sweep.json', 'st-run.json', 'walk7.log'))
        with open(sweep, 'w') as f:
            json.dump({'meta': {'commit': 'eeeeeee1'}, 'results': [
                {'quest': 1, 'status': 'pass'}, {'quest': 2, 'status': 'pass'}, {'quest': 3, 'status': 'fail'},
                {'quest': 9, 'status': 'fail'}]}, f)
        with open(report, 'w') as f:
            json.dump(day_one_report(), f)
        with open(log, 'w') as f:
            f.write('12 done 1 0 0 0 100\n30 path 77 5 0 5 100\n40 event 30 6 0 6 100\n')
        return sweep, report, log

    def test_status_takes_the_best_evidence_client_over_run_over_sweep(self):
        sweep, report, log = self.evidence_files()
        q, m, failed = status.evidence([sweep], [report + '=eeeeeee1'], [log + '=eeeeeee1'])
        walk = recording.rec_id(log)  # the log's hash, not its file name (a name may carry a review round)
        self.assertRegex(walk, '^[0-9a-f]{10}$')
        self.assertEqual(q[1], ('client@eeeeeee1', walk))  # the walk beats the sweep
        self.assertEqual(q[2], ('run@eeeeeee1', None))  # the bot run beats the sweep
        self.assertEqual(m[77], ('client@eeeeeee1', walk))
        self.assertEqual(failed, {3, 9})
        # A public event won in the walk sets its step, never a path mission of the same number.
        src = {'bez': 'eeeeeee1', 'v': 1, 'steps': [step('event', e=30, ok='broken:K5'), step('path', m=30)]}
        out = status.update(src, q, m, failed, 'eeeeeee1')
        self.assertEqual([(x['ok'], x.get('rec')) for x in src['steps']], [('client@eeeeeee1', walk), ('untested', None)])
        self.assertIn('event 30: broken:K5 -> client@eeeeeee1 (no longer broken)', out)
        q, _, failed = status.evidence([sweep])
        self.assertEqual(q[1][0], 'sweep@eeeeeee1')  # a stuck bot run is no evidence either way

    def test_status_sets_steps_keeps_a_fix_the_evidence_holds_and_reports_a_regression(self):
        sweep, report, _ = self.evidence_files()
        q, m, failed = status.evidence([sweep], [report + '=eeeeeee1'])

        def src():
            return {'bez': 'aaaaaaa1', 'v': 1, 'steps': [
                dict(GOOD[0], ok='sweep@aaaaaaa1'), dict(GOOD[2], ok='broken:K1', fix='#900@fffffff1'),
                step('accept', 3, ok='sweep@aaaaaaa1'), step('accept', 9, ok='broken:K2'), step('goto', ok='untested')]}
        # eeeeeee1 holds the fix (or its history is unknown, or nobody asks): it works with the fix, which stays
        for behind in (lambda a, b: False, lambda a, b: None, None):
            one = src()
            out = status.update(one, q, m, failed, 'eeeeeee1', behind)
            self.assertEqual(one['steps'][1]['fix'], '#900@fffffff1')
            self.assertIn('quest 2: broken:K1 -> run@eeeeeee1 (no longer broken, with fix #900@fffffff1)', out)
        # eeeeeee1 does not hold fffffff1: it works without the fix, which goes
        asked = []
        src = src()
        out = status.update(src, q, m, failed, 'eeeeeee1', lambda a, b: asked.append((a, b)) or True)
        self.assertEqual(asked, [('eeeeeee1', 'fffffff1')])  # the evidence commit against the fix's commit
        oks = [s['ok'] for s in src['steps']]
        self.assertEqual(oks, ['sweep@eeeeeee1', 'run@eeeeeee1', 'untested', 'broken:K2', 'untested'])
        self.assertNotIn('fix', src['steps'][1])
        self.assertIn('quest 2: broken:K1 -> run@eeeeeee1 (no longer broken)', out)
        self.assertTrue(any('quest 3' in c and 'regression' in c for c in out), out)
        self.assertEqual((src['bez'], src['v']), ('eeeeeee1', 2))
        self.assertEqual(status.update(src, q, m, failed, 'eeeeeee1'), [])  # nothing left to change

    def test_status_reads_a_day_one_report_with_its_commit_given(self):
        _, report, _ = self.evidence_files()
        q, _, _ = status.evidence(reports=[report + '=eeeeeee1'])
        self.assertEqual(q, {2: ('run@eeeeeee1', None)})  # only the quest with completed_ms
        routes = os.path.join(self.tmp, 'rp-routes')
        os.makedirs(os.path.join(routes, 'exile'))
        with open(os.path.join(routes, 'exile', '01-zone.json'), 'w') as f:
            f.write(build.dump({'faction': 'exile', 'band': '1-15', 'v': 1, 'bez': 'eeeeeee1', 'steps': GOOD}))
        err = io.StringIO()
        with contextlib.redirect_stderr(err), self.assertRaises(SystemExit):
            status.main(['--bez', 'eeeeeee1', '--report', report, '--check'], root=routes, behind=SAME)  # no =COMMIT: refused
        self.assertIn('REPORT=COMMIT', err.getvalue())
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(status.main(['--bez', 'eeeeeee1', '--report', report + '=eeeeeee1', '--check'],
                                         root=routes, behind=SAME), 1)
        self.assertIn('quest 2: untested -> run@eeeeeee1', out.getvalue())

    def test_status_takes_only_the_routes_factions_evidence(self):
        sweep, report = (os.path.join(self.tmp, n) for n in ('fa-sweep.json', 'fa-run.json'))
        with open(sweep, 'w') as f:  # quest 1 passes for the Dominion and fails for the Exiles
            json.dump({'meta': {'commit': 'eeeeeee1'}, 'results': [
                {'quest': 1, 'faction': 'dominion', 'status': 'pass'}, {'quest': 1, 'faction': 'exile', 'status': 'fail'},
                {'quest': 2, 'faction': 'exile', 'status': 'pass'}]}, f)
        run = day_one_report()
        run['config']['faction_name'] = 'Dominion'
        with open(report, 'w') as f:
            json.dump(run, f)
        q, _, failed = status.evidence([sweep], [report + '=eeeeeee1'], faction='exile')
        self.assertEqual((set(q), failed), ({2}, {1}))  # neither the Dominion pass nor the Dominion run
        self.assertEqual(q[2][0], 'sweep@eeeeeee1')  # the Dominion run handed quest 2 in: not counted
        q, _, failed = status.evidence([sweep], [report + '=eeeeeee1'], faction='dominion')
        self.assertEqual((q[1][0], q[2][0], failed), ('sweep@eeeeeee1', 'run@eeeeeee1', set()))
        routes = os.path.join(self.tmp, 'fa-routes')
        os.makedirs(os.path.join(routes, 'exile'))
        with open(os.path.join(routes, 'exile', '01-zone.json'), 'w') as f:
            f.write(build.dump({'faction': 'exile', 'band': '1-15', 'v': 1, 'bez': 'eeeeeee1',
                                'steps': [dict(GOOD[0], ok='sweep@eeeeeee1')]}))
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(status.main(['--bez', 'eeeeeee1', '--sweep', sweep, '--check'], root=routes, behind=SAME), 1)
        self.assertIn('quest 1: sweep@eeeeeee1 -> untested (regression', out.getvalue())

    def test_status_a_sweep_failure_passed_elsewhere_is_no_regression(self):
        sweep, report = (os.path.join(self.tmp, n) for n in ('pe-sweep.json', 'pe-run.json'))
        with open(sweep, 'w') as f:
            json.dump({'meta': {'commit': 'eeeeeee1'}, 'results': [{'quest': 2, 'status': 'fail'}]}, f)
        with open(report, 'w') as f:
            json.dump(day_one_report(), f)  # quest 2 handed in
        q, _, failed = status.evidence([sweep], [report + '=eeeeeee1'])
        self.assertEqual((q[2][0], failed), ('run@eeeeeee1', set()))

    def test_status_drops_the_recording_when_the_evidence_has_none(self):
        src = {'bez': 'eeeeeee1', 'v': 1, 'steps': [dict(GOOD[0], ok='client@aaaaaaa1', rec='walk7')]}
        status.update(src, {1: ('sweep@eeeeeee1', None)}, {}, set(), 'eeeeeee1')
        self.assertEqual(src['steps'][0]['ok'], 'sweep@eeeeeee1')
        self.assertNotIn('rec', src['steps'][0])

    def test_status_changes_only_the_route_files_named(self):
        sweep, _, _ = self.evidence_files()
        routes = os.path.join(self.tmp, 'nm-routes')
        os.makedirs(os.path.join(routes, 'exile'))
        paths = [os.path.join(routes, 'exile', n) for n in ('01-a.json', '02-b.json')]
        for path in paths:
            with open(path, 'w') as f:
                f.write(build.dump({'faction': 'exile', 'band': '1-15', 'v': 1, 'bez': 'eeeeeee1', 'steps': GOOD[:2]}))
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(status.main(['--bez', 'eeeeeee1', '--sweep', sweep, paths[1]], root=routes, behind=SAME), 0)
        oks = []
        for path in paths:
            with open(path) as f:
                oks.append(json.load(f)['steps'][0]['ok'])
        self.assertEqual(oks, ['untested', 'sweep@eeeeeee1'])

    def test_status_refuses_evidence_measured_without_bez(self):
        sweep, _, _ = self.evidence_files()
        routes = os.path.join(self.tmp, 'old-routes')
        os.makedirs(os.path.join(routes, 'exile'))
        path = os.path.join(routes, 'exile', '01-zone.json')
        with open(path, 'w') as f:
            f.write(build.dump({'faction': 'exile', 'band': '1-15', 'v': 1, 'bez': 'aaaaaaa1', 'steps': GOOD}))
        with contextlib.redirect_stdout(io.StringIO()) as out:  # the sweep (eeeeeee1) is older than --bez fffffff1
            self.assertEqual(status.main(['--bez', 'fffffff1', '--sweep', sweep], root=routes,
                                         behind=lambda c, b: (c, b) == ('eeeeeee1', 'fffffff1')), 2)
        self.assertIn('eeeeeee1', out.getvalue())
        with open(path) as f:
            self.assertEqual(json.load(f)['bez'], 'aaaaaaa1')  # nothing written
        with contextlib.redirect_stdout(io.StringIO()) as out:  # a commit the checkout does not have: a warning
            self.assertEqual(status.main(['--bez', 'fffffff1', '--sweep', sweep, '--check'], root=routes,
                                         behind=lambda c, b: None), 1)
        self.assertIn('warning: evidence commit eeeeeee1', out.getvalue())
        env = {k: v for k, v in os.environ.items() if k != 'BEZGELOR_DIR'}
        with unittest.mock.patch.dict(os.environ, env, clear=True), contextlib.redirect_stderr(io.StringIO()) as err:
            with self.assertRaises(SystemExit):
                status.main(['--bez', 'fffffff1', '--sweep', sweep], root=routes)
        self.assertIn('BEZGELOR_DIR', err.getvalue())

    def test_status_drops_a_fix_the_evidence_commit_does_not_hold(self):
        sweep, _, _ = self.evidence_files()
        routes = os.path.join(self.tmp, 'fx-routes')
        os.makedirs(os.path.join(routes, 'exile'))
        path = os.path.join(routes, 'exile', '01-zone.json')
        with open(path, 'w') as f:
            f.write(build.dump({'faction': 'exile', 'band': '1-15', 'v': 1, 'bez': 'eeeeeee1',
                                'steps': [dict(GOOD[0], fix='#900@fffffff1')]}))
        with contextlib.redirect_stdout(io.StringIO()):  # eeeeeee1 holds --bez, not the fix's fffffff1
            self.assertEqual(status.main(['--bez', 'eeeeeee1', '--sweep', sweep], root=routes,
                                         behind=lambda c, b: b == 'fffffff1'), 0)
        with open(path) as f:
            self.assertNotIn('fix', json.load(f)['steps'][0])

    def test_status_check_fails_when_behind_then_passes_after_a_write(self):
        sweep, _, _ = self.evidence_files()
        routes = os.path.join(self.tmp, 'st-routes')
        os.makedirs(os.path.join(routes, 'exile'))
        path = os.path.join(routes, 'exile', '01-zone.json')
        with open(path, 'w') as f:
            f.write(build.dump({'faction': 'exile', 'band': '1-15', 'zone': 5, 'w': W, 'v': 1, 'bez': 'aaaaaaa1',
                                'steps': GOOD}))
        quiet = contextlib.redirect_stdout(io.StringIO())
        with quiet:
            self.assertEqual(status.main(['--bez', 'eeeeeee1', '--sweep', sweep, '--check'], root=routes, behind=SAME), 1)
            self.assertEqual(status.main(['--bez', 'eeeeeee1', '--sweep', sweep], root=routes, behind=SAME), 0)
            self.assertEqual(status.main(['--bez', 'eeeeeee1', '--sweep', sweep, '--check'], root=routes, behind=SAME), 0)
        with open(path) as f:
            src = json.load(f)
        self.assertEqual({s['ok'] for s in src['steps']}, {'sweep@eeeeeee1'})
        self.assertNotIn('_file', src)

    # diff.py ----------------------------------------------------------------------------------------------------

    def test_diff_names_quests_added_removed_fixed_and_broken(self):
        def band(steps, v, bez):
            return {('exile', '1-15'): [{'faction': 'exile', 'band': '1-15', 'v': v, 'bez': bez, 'steps': steps}]}
        old = band([dict(GOOD[0], ok='run@aaaaaaa1'), dict(GOOD[2], ok='broken:K1'), dict(GOOD[4], ok='run@aaaaaaa1'),
                    step('accept', 9, ok='run@aaaaaaa1'), step('path', m=77, ok='untested')], 1, 'aaaaaaa1')
        new = band([dict(GOOD[0], ok='untested'), dict(GOOD[2], ok='run@bbbbbbb2', fix='#900@abcdef1'),
                    dict(GOOD[4], ok='run@bbbbbbb2'), step('accept', 3, ok='run@bbbbbbb2')], 2, 'bbbbbbb2')
        out = '\n'.join(diff.diff(old, new))
        self.assertIn('v1 -> v2, Bezgelor aaaaaaa1 -> bbbbbbb2', out)
        self.assertIn('quests added: 3', out)
        self.assertIn('quests removed: 9', out)
        self.assertIn('missions removed: 77', out)
        self.assertIn('quest 2: now works (run@bbbbbbb2); fix #900@abcdef1', out)  # its broken step outweighed the turn-in
        self.assertIn('quest 1: no longer works (untested, was run@aaaaaaa1)', out)
        self.assertIn('steps: 5 -> 4', out)
        self.assertEqual(diff.diff(new, new), [])
        self.assertIn('new route', diff.diff({}, new)[0])

    # recording.py -----------------------------------------------------------------------------------------------

    LOG = ['12 accept 5 12 0 -8 7', '20 obj 5 0 1 30 0 -8 7', 'not an event', '25 obj 5 0 2 40 0 -9 7',
           '31 mark 41 0 -9 7 the cave is closed', '40 done 5 14 0 -9 7', '41 level 4', '42 death 1 0 2 7',
           '50 path 77 5 0 5 7', '51 obj x y', '60 event 30 6 0 6 7']

    def test_recording_turns_a_log_into_steps_in_order(self):
        events = recording.parse(self.LOG)
        self.assertEqual(len(events), 9)  # the line that is not an event and the bad numbers are skipped
        self.assertEqual(events[3], (31, 'mark', [41, 0, -9, 7], 'the cave is closed'))
        with contextlib.redirect_stdout(io.StringIO()) as out:
            steps = recording.steps_from(events, 'walk7', 'client@abcdef12')
        self.assertEqual([(s['k'], s.get('q', s.get('m', s.get('e')))) for s in steps],
                         [('accept', 5), ('obj', 5), ('turnin', 5), ('path', 77), ('event', 30)])
        self.assertEqual((steps[4]['at'], steps[4]['opt']), ([6, 0, 6], 1))
        self.assertEqual(steps[1]['at'], [40, 0, -9])  # where the count last went up
        self.assertEqual(steps[3]['opt'], 1)
        self.assertEqual({(s['src'], s['ok'], s['rec'], s['w']) for s in steps}, {('recorded', 'client@abcdef12', 'walk7', 7)})
        self.assertIn('the cave is closed', out.getvalue())  # a mark is printed
        self.assertNotIn('cave', json.dumps(steps))  # and never written: a route holds no text

    def test_recording_writes_a_source_check_accepts_and_never_overwrites(self):
        log, out = os.path.join(self.tmp, 'walk8.log'), os.path.join(self.tmp, 'rec-route.json')
        with open(log, 'w') as f:
            f.write('\n'.join(self.LOG) + '\n')
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(recording.main([log, '--faction', 'exile', '--band', '1-15', '--out', out, '--bez', 'abcdef12']), 0)
        with open(out) as f:
            src = json.load(f)
        self.assertEqual((src['w'], src['bez'], len(src['steps'])), (7, 'abcdef12', 5))
        self.assertEqual(check.check_head(src), [])
        self.assertNotIn('walk8', json.dumps(src))  # the log's file name is not in the route: its hash is
        self.assertEqual({s['rec'] for s in src['steps']}, {recording.rec_id(log)})
        with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
            recording.main([log, '--faction', 'exile', '--band', '1-15', '--out', out])
        with contextlib.redirect_stdout(io.StringIO()):
            recording.main([log, '--faction', 'exile', '--band', '1-15', '--out', out, '--force'])
        with open(out) as f:
            self.assertEqual({s['ok'] for s in json.load(f)['steps']}, {'untested'})  # no --bez: untested

    @unittest.skipUnless(shutil.which('lua5.1'), 'needs lua5.1')
    def test_recording_reads_what_the_addons_recorder_writes(self):
        script = os.path.join(self.tmp, 'rec.lua')
        with open(script, 'w') as f:
            f.write('''
EldanUI_Levelling = {}
local LV = EldanUI_Levelling
LV.E = { db = { char = {}, profile = { levelling = {} } } }
Apollo = { RegisterEventHandler = function() end }
Quest = { QuestState_Accepted = 1, QuestState_Completed = 3 }
dofile("EldanUI_Levelling/Recorder.lua")
local x = 12.4
LV.rt = { pos = function() return x, 0, -7.6 end, world = function() return 7 end, level = function() return 4 end }
local function Q(id) return { GetId = function() return id end, GetObjectiveCompleted = function() return 2 end } end
LV:Record("start")
LV:OnQuestRecord(Q(5), 1)
x = 30
LV:OnRecObjective(Q(5), 1)
LV:Record("mark by the bridge")
LV:OnQuestRecord(Q(5), 3)
LV:OnRecMission({ GetId = function() return 77 end })
LV:OnRecEvent({ GetId = function() return 154 end })
LV:OnDeath()
LV:OnRecLevel(4)
io.write(LV:RecText())
''')
        text = subprocess.run(['lua5.1', script], cwd=REPO, capture_output=True, text=True, check=True).stdout
        with contextlib.redirect_stdout(io.StringIO()):
            steps = recording.steps_from(recording.parse(text.splitlines()), 'r', 'untested')
        self.assertEqual([(s['k'], s.get('q', s.get('m', s.get('e'))), s.get('obj'), s['at'], s['w']) for s in steps],
                         [('accept', 5, None, [12, 0, -8], 7), ('obj', 5, 1, [30, 0, -8], 7),
                          ('turnin', 5, None, [30, 0, -8], 7), ('path', 77, None, [30, 0, -8], 7),
                          ('event', 154, None, [30, 0, -8], 7)])


# A review round's tag ("review r" and a number, a round number and "#" a finding, a recording named by its round) is
# a private plan's reference: none in any file the repository holds.
ROUND = re.compile(r'review r\d+|\(r\d+ #\d+\)|\br\d+[a-z]?-recording')


class PublicFiles(unittest.TestCase):
    def test_no_review_round_tags_in_the_repository(self):
        root = os.path.join(HERE, '..', '..')
        r = subprocess.run(['git', '-C', root, 'ls-files', '-z'], capture_output=True, text=True)
        if r.returncode != 0:
            self.skipTest('not a git checkout')  # a package: its files are checked where they are made
        hits = []
        for name in filter(None, r.stdout.split('\0')):
            try:
                with open(os.path.join(root, name), encoding='utf-8') as f:
                    text = f.read()
            except (UnicodeDecodeError, IsADirectoryError, FileNotFoundError):
                continue  # art, or a file deleted in the work tree
            hits += ['%s:%d' % (name, text.count('\n', 0, m.start()) + 1) for m in ROUND.finditer(text)]
        self.assertEqual(hits, [])

    def test_the_rule_finds_each_form(self):
        for text in ('(review r' + '2 #6)', 'levelling-r' + '7b-recording-x', 'per r' + '3 #11 (r' + '3 #11)'):
            self.assertTrue(ROUND.search(text), text)
        self.assertIsNone(ROUND.search('client check: a done objective, r2-d2, review rules'))


if __name__ == '__main__':
    unittest.main()
