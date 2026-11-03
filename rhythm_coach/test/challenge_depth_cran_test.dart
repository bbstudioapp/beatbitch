import 'dart:math';

import 'package:beat_bitch/career/models/challenge.dart';
import 'package:beat_bitch/career/models/specialization.dart';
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
}) =>
    ChallengeService().buildForSession(
      profile: profile,
      ceilings: const {},
      excludeAxes: const {},
      rng: Random(seed),
      isTutorial: false,
      maxChallengeDurationSeconds: 60,
      showcaseBranch: showcase,
    );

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
}
