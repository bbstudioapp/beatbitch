import 'package:beat_bitch/career/models/career_generation_inputs.dart';
import 'package:beat_bitch/career/models/phrase_bank.dart';
import 'package:beat_bitch/career/services/generation/career_session_generator.dart';
import 'package:beat_bitch/career/services/milestone_loader.dart';
import 'package:beat_bitch/career/services/milestone_service.dart';
import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/services/capability_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<PhraseEntry> _p(List<String> texts) =>
    texts.map((t) => PhraseEntry(text: t)).toList();

PhraseBank _bank() => PhraseBank(
      byMode: {
        for (final m in SessionMode.values)
          m: {
            'soft': _p(['s']),
            'medium': _p(['m']),
            'hard': _p(['h']),
            'boost': _p(['b']),
            'finale': _p(['f']),
          },
      },
      congrats: _p(['bravo']),
      intros: _p(['intro']),
    );

CapabilityProfile _profondeur(Position p) => CapabilityProfile({
      CapabilityAxis.rhythmDepthMax: CapabilityAxisState(
        best: p.index.toDouble(),
        comfort: p.index.toDouble(),
        successRate: 0.9,
        lastSeenSession: 1,
      ),
    });

const _profondeurs = [
  Position.head,
  Position.mid,
  Position.throat,
  Position.full
];

List<Session> _seances(Position profondeur, Set<UnlockKey> unlocked) => [
      for (var seed = 0; seed < 30; seed++)
        CareerSessionGenerator(seed: seed)
            .generate(
              level: 18,
              bank: _bank(),
              unlockedKeys: unlocked,
              humiliationCareer: 400,
              obedience: 300,
              anatomy: const AnatomyProfile(hasBalls: true),
              capability: CapabilityInputs(profile: _profondeur(profondeur)),
            )
            .session,
    ];

SessionMode _mode(Session s, SessionStep step) => step.mode ?? s.defaultMode;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final profondeur in _profondeurs) {
    test('profondeur ${profondeur.name} : gober les boules, débloqué, est tiré',
        () {
      var suckle = 0;
      var suckleBoules = 0;
      for (final s in _seances(profondeur, UnlockKey.values.toSet())) {
        for (final step in s.steps) {
          if (step.isTextOnly || _mode(s, step) != SessionMode.suckle) continue;
          suckle++;
          if (step.to == Position.balls) suckleBoules++;
        }
      }
      expect(suckle, greaterThan(0), reason: 'témoin : du suckle est tiré');
      expect(suckleBoules, greaterThan(0),
          reason: '$suckle suckle, aucun sur les boules');
    });

    test(
        'profondeur ${profondeur.name} : la finale lécher les boules sort '
        'sans tenue profonde', () {
      final sansTenueProfonde = UnlockKey.values.toSet()
        ..removeAll({
          UnlockKey.throatHold,
          UnlockKey.fullHold,
          UnlockKey.finalHoldThroat,
          UnlockKey.finalHoldFull,
        });
      final finales = [
        for (final s in _seances(profondeur, sansTenueProfonde))
          for (final step in s.steps)
            if (!step.isTextOnly && step.time == s.finalStepTime)
              '${_mode(s, step).name}:${step.to?.name}',
      ];
      expect(finales, contains('lick:balls'), reason: 'finales : $finales');
    });
  }

  test('les jalons des boules sont candidats même à profondeur head', () async {
    final catalogue = await MilestoneLoader().load();
    const jalons = [
      'intro_balls_lick',
      'balls_hold_short',
      'intro_suckle_balls',
      'balls_beg',
    ];
    for (final id in jalons) {
      final svc = MilestoneService()
        ..seedForTest(
          catalog: catalogue,
          completed: {
            for (final m in catalogue)
              if (m.id != id) m.id,
          },
        );
      final candidats = svc.allPendingFor(
        humiliationScore: 400,
        obedience: 300,
        playerLevel: 40,
        capabilityProfile: _profondeur(Position.head),
        anatomy: const AnatomyProfile(hasBalls: true),
      );
      expect(candidats.map((m) => m.id), contains(id));
    }
  });

  int suckleBoulesHerite(Position plafond) {
    var suckle = 0;
    var boules = 0;
    for (var seed = 0; seed < 30; seed++) {
      final s = CareerSessionGenerator(seed: seed)
          .generate(
            level: 14,
            bank: _bank(),
            lengthChoice: SessionLengthChoice.moyenne,
            humiliationCareer: 150,
            obedience: 100,
            unlockedKeys: const {},
            anatomy: const AnatomyProfile(hasBalls: true),
            custom:
                CustomOverrides(maxDepthIndex: plafond.index, noStats: true),
          )
          .session;
      for (final step in s.steps) {
        if (step.isTextOnly || _mode(s, step) != SessionMode.suckle) continue;
        suckle++;
        if (step.to == Position.balls) boules++;
      }
    }
    expect(suckle, greaterThan(0), reason: 'témoin : du suckle est tiré');
    return boules;
  }

  test('mode hérité : gober les boules suit le plafond de profondeur', () {
    expect(suckleBoulesHerite(Position.balls), greaterThan(0));
    expect(suckleBoulesHerite(Position.full), 0);
  });
}
