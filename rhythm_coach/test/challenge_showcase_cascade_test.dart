import 'dart:math';

import 'package:beat_bitch/career/models/session_length_choice.dart';
import 'package:beat_bitch/career/models/specialization.dart';
import 'package:beat_bitch/career/services/challenge_service.dart';
import 'package:beat_bitch/services/capability_axis.dart';
import 'package:beat_bitch/services/capability_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tirages imposés dans l'ordre des axes éligibles : Gumbel ≈ 0,37 pour la profondeur, ≈ 27,6 pour la tenue gorge.
class _BruitImpose implements Random {
  final _tirages = [0.5, 1e-12];
  var _i = 0;

  @override
  double nextDouble() => _tirages[_i++];

  @override
  int nextInt(int max) => throw UnimplementedError();

  @override
  bool nextBool() => throw UnimplementedError();
}

/// Tenue gorge 0,385 sous la profondeur au score : un bruit tiré au hasard la fait tirer moins d'une fois sur 2 000.
const _tenueGorgeLoinSous = CapabilityProfile({
  CapabilityAxis.rhythmDepthMax: CapabilityAxisState(
    best: 3.0,
    comfort: 3.0,
    successRate: 0.9,
    lastSeenSession: 1,
  ),
  CapabilityAxis.holdThroatStreak: CapabilityAxisState(
    best: 10.0,
    comfort: 10.0,
    successRate: 0.2,
    lastSeenSession: 1,
  ),
});

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('ChallengeService.buildForSession — cascade showcase', () {
    test('showcase=endurance + axe pilotant prouvé → pick branche prioritaire',
        () async {
      final svc = ChallengeService();
      const profile = CapabilityProfile({
        CapabilityAxis.rhythmDepthMax: CapabilityAxisState(
          best: 3.0,
          comfort: 3.0,
          successRate: 0.9,
          lastSeenSession: 1,
        ),
        CapabilityAxis.holdThroatStreak: CapabilityAxisState(
          best: 10.0,
          comfort: 10.0,
          successRate: 0.9,
          lastSeenSession: 1,
        ),
      });
      final challenge = await svc.buildForSession(
        profile: profile,
        ceilings: const {},
        excludeAxes: const {},
        rng: Random(0),
        isTutorial: false,
        maxChallengeDurationSeconds: _noTruncationCap,
        showcaseBranch: SpecializationBranch.endurance,
      );
      expect(challenge, isNotNull);
      expect(challenge!.axis, CapabilityAxis.holdThroatStreak);
      expect(challenge.isExploratory, isFalse);
      expect(challenge.branch, SpecializationBranch.endurance);
    });

    test(
        'showcase=endurance mais aucun axe endurance prouvé → fallback overload',
        () async {
      final svc = ChallengeService();
      const profile = CapabilityProfile({
        CapabilityAxis.rhythmDepthMax: CapabilityAxisState(
          best: 3.0,
          comfort: 3.0,
          successRate: 0.9,
          lastSeenSession: 1,
        ),
      });
      final challenge = await svc.buildForSession(
        profile: profile,
        ceilings: const {},
        excludeAxes: const {},
        rng: Random(0),
        isTutorial: false,
        maxChallengeDurationSeconds: _noTruncationCap,
        showcaseBranch: SpecializationBranch.endurance,
      );
      expect(challenge, isNotNull);
      expect(challenge!.axis, CapabilityAxis.rhythmDepthMax);
    });

    test('showcase=null → comportement standard (pickOverloadAxis)', () async {
      final svc = ChallengeService();
      final challenge = await svc.buildForSession(
        profile: _tenueGorgeLoinSous,
        ceilings: const {},
        excludeAxes: const {},
        rng: _BruitImpose(),
        isTutorial: false,
        maxChallengeDurationSeconds: _noTruncationCap,
      );
      expect(challenge, isNotNull);
      expect(challenge!.axis, CapabilityAxis.holdThroatStreak);
    });

    test('showcase=endurance + axe excluded → fallback', () async {
      final svc = ChallengeService();
      // Profondeur full prouvée pour permettre les défis holdFullStreak.
      const profile = CapabilityProfile({
        CapabilityAxis.rhythmDepthMax: CapabilityAxisState(
          best: 4.0,
          comfort: 4.0,
          successRate: 0.9,
          lastSeenSession: 1,
        ),
        CapabilityAxis.holdThroatStreak: CapabilityAxisState(
          best: 10.0,
          comfort: 10.0,
          successRate: 0.9,
          lastSeenSession: 1,
        ),
        CapabilityAxis.holdFullStreak: CapabilityAxisState(
          best: 8.0,
          comfort: 8.0,
          successRate: 0.9,
          lastSeenSession: 2,
        ),
      });
      final challenge = await svc.buildForSession(
        profile: profile,
        ceilings: const {},
        excludeAxes: {CapabilityAxis.holdThroatStreak},
        rng: Random(0),
        isTutorial: false,
        maxChallengeDurationSeconds: _noTruncationCap,
        showcaseBranch: SpecializationBranch.endurance,
      );
      expect(challenge, isNotNull);
      expect(challenge!.axis, CapabilityAxis.holdFullStreak);
    });

    test(
        'showcase=endurance + 2 axes endurance prouvés → pick le plus ancien (lastSeen min)',
        () async {
      final svc = ChallengeService();
      const profile = CapabilityProfile({
        CapabilityAxis.rhythmDepthMax: CapabilityAxisState(
          best: 4.0,
          comfort: 4.0,
          successRate: 0.9,
          lastSeenSession: 1,
        ),
        CapabilityAxis.holdThroatStreak: CapabilityAxisState(
          best: 10.0,
          comfort: 10.0,
          successRate: 0.9,
          lastSeenSession: 5,
        ),
        CapabilityAxis.holdFullStreak: CapabilityAxisState(
          best: 8.0,
          comfort: 8.0,
          successRate: 0.9,
          lastSeenSession: 2,
        ),
      });
      final challenge = await svc.buildForSession(
        profile: profile,
        ceilings: const {},
        excludeAxes: const {},
        rng: Random(0),
        isTutorial: false,
        maxChallengeDurationSeconds: _noTruncationCap,
        showcaseBranch: SpecializationBranch.endurance,
      );
      expect(challenge, isNotNull);
      expect(challenge!.axis, CapabilityAxis.holdFullStreak);
    });

    test('showcase=obeissance (aucun axe pilotant) → fallback overload',
        () async {
      final svc = ChallengeService();
      final challenge = await svc.buildForSession(
        profile: _tenueGorgeLoinSous,
        ceilings: const {},
        excludeAxes: const {},
        rng: _BruitImpose(),
        isTutorial: false,
        maxChallengeDurationSeconds: _noTruncationCap,
        showcaseBranch: SpecializationBranch.obeissance,
      );
      expect(challenge, isNotNull);
      expect(challenge!.axis, CapabilityAxis.holdThroatStreak);
    });
  });
}

/// Le plafond du plus long des formats ne tronque aucun seuil de ces tests.
final _noTruncationCap = SessionLengthChoice.longue.maxChallengeDurationSeconds;
