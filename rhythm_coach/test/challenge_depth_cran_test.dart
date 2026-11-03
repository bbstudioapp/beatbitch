import 'dart:math';

import 'package:beat_bitch/career/models/challenge.dart';
import 'package:beat_bitch/career/models/specialization.dart';
import 'package:beat_bitch/career/models/unlock_key.dart';
import 'package:beat_bitch/career/services/challenge_service.dart';
import 'package:beat_bitch/career/services/challenges/challenge_segment_builder.dart';
import 'package:beat_bitch/controllers/session_controller.dart';
import 'package:beat_bitch/models/session_step.dart';
import 'package:beat_bitch/services/capability_axis.dart';
import 'package:beat_bitch/services/capability_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

CapabilityProfile _profondeur(Position comfort) => CapabilityProfile({
      CapabilityAxis.rhythmDepthMax: CapabilityAxisState(
        best: comfort.index.toDouble(),
        comfort: comfort.index.toDouble(),
        successRate: 0.9,
        lastSeenSession: 1,
      ),
    });

Future<Challenge?> _defi(
  CapabilityProfile profile, {
  int seed = 0,
  SpecializationBranch? showcase,
  Set<UnlockKey> unlocks = const {},
}) =>
    ChallengeService().buildForSession(
      profile: profile,
      ceilings: const {},
      excludeAxes: const {},
      rng: Random(seed),
      isTutorial: false,
      maxChallengeDurationSeconds: 60,
      showcaseBranch: showcase,
      unlocks: unlocks,
    );

const _socle = {UnlockKey.basics, UnlockKey.rhythmMidBasic};

Future<List<Challenge?>> _defis(
  CapabilityProfile profile,
  Set<UnlockKey> unlocks, {
  int graines = 20,
}) async =>
    [
      for (var seed = 0; seed < graines; seed++)
        await _defi(profile, seed: seed, unlocks: unlocks),
      await _defi(profile,
          unlocks: unlocks, showcase: SpecializationBranch.profondeur),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final comfort in [Position.head, Position.mid, Position.throat]) {
    test('comfort ${comfort.name} : le défi fait jouer le cran qu\'il crédite',
        () async {
      final profile = _profondeur(comfort);
      final ch = await _defi(profile);
      expect(ch?.axis, CapabilityAxis.rhythmDepthMax, reason: 'témoin');

      final builder = builderForAxis(ch!.axis)
        ..start(
            challenge: ch, profile: profile, unlocks: const {}, rng: Random(0));
      final joues = <Position>[];
      for (var s = builder.next(); s != null; s = builder.next()) {
        joues.add(s.to!);
      }
      expect(builder.thresholdReached, isTrue, reason: 'témoin');

      final credit = challengeReachedValue(ch, extensionsCount: 0).toInt();
      expect(credit, comfort.index + 1);
      expect(joues.map((p) => p.index).reduce(max), credit,
          reason: 'joué : ${joues.map((p) => p.name)}, '
              'crédité : ${Position.values[credit].name}');
    });
  }

  test('à full, plus aucun défi de profondeur', () async {
    final profile = _profondeur(Position.full);
    for (var seed = 0; seed < 20; seed++) {
      final ch = await _defi(profile, seed: seed);
      expect(ch?.axis, isNot(CapabilityAxis.rhythmDepthMax));
    }
    final vitrine =
        await _defi(profile, showcase: SpecializationBranch.profondeur);
    expect(vitrine?.axis, isNot(CapabilityAxis.rhythmDepthMax),
        reason: 'branche vitrine profondeur');
  });

  test('comfort au-delà de full (profil pollué) : aucun défi de profondeur',
      () async {
    final defis = await _defis(_profondeur(Position.balls), const {});
    expect(defis.map((c) => c?.axis),
        isNot(contains(CapabilityAxis.rhythmDepthMax)));
  });

  for (final (comfort, cible, deblocage) in [
    (Position.throat, Position.full, UnlockKey.fullPulse),
    (Position.mid, Position.throat, UnlockKey.throatPulse),
  ]) {
    test(
        'comfort ${comfort.name} : défi vers ${cible.name} seulement avec '
        '${deblocage.name}', () async {
      final profile = _profondeur(comfort);
      final sans = await _defis(profile, _socle);
      expect(sans.map((c) => c?.axis),
          isNot(contains(CapabilityAxis.rhythmDepthMax)));

      final avec = await _defis(profile, {..._socle, deblocage});
      final profondeur =
          avec.where((c) => c?.axis == CapabilityAxis.rhythmDepthMax);
      expect(profondeur, isNotEmpty, reason: 'témoin');
      expect(profondeur.map((c) => c!.to).toSet(), {cible});
    });
  }

  test('défi exploratoire head→throat seulement avec throatPulse', () async {
    const vierge = CapabilityProfile({});
    final sans = await _defis(vierge, _socle, graines: 200);
    expect(sans.map((c) => c?.axis),
        isNot(contains(CapabilityAxis.rhythmDepthMax)));

    final avec =
        await _defis(vierge, {..._socle, UnlockKey.throatPulse}, graines: 200);
    final profondeur =
        avec.where((c) => c?.axis == CapabilityAxis.rhythmDepthMax);
    expect(profondeur, isNotEmpty, reason: 'témoin');
    expect(profondeur.map((c) => c!.to).toSet(), {Position.throat});
  });
}
