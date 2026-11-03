import 'dart:math';

import 'package:beat_bitch/career/models/career_generation_inputs.dart';
import 'package:beat_bitch/career/models/phrase_bank.dart';
import 'package:beat_bitch/career/services/challenge_service.dart';
import 'package:beat_bitch/career/services/generation/career_session_generator.dart';
import 'package:beat_bitch/services/capability_service.dart';
import 'package:beat_bitch/services/capability_tracker.dart';
import 'package:beat_bitch/services/saliva_engine.dart';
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

const int _now = 60;

typedef _Ax = (double best, double comfort, double sr, int seen);

/// Joueuse aguerrie, fond prouvé, mains coupées depuis 10 séances : tous les
/// axes surchargeables renseignés, la plupart vus à chaque séance avec une
/// confiance haute, la tenue au fond un cran en dessous.
Map<CapabilityAxis, _Ax> _aguerrie({
  int biffleSeen = _now - 10,
  int holdFullSeen = _now,
}) =>
    {
      CapabilityAxis.gorgeApneeStreak: (100, 102, 0.97, _now),
      CapabilityAxis.gorgeEngagementStreak: (200, 120, 0.98, _now),
      CapabilityAxis.gorgeCrossingsBpmThroat: (280, 160, 0.62, _now),
      CapabilityAxis.gorgeCrossingsBpmFull: (280, 170, 0.42, _now),
      CapabilityAxis.rhythmBpmCeilShallow: (280, 280, 0.45, _now),
      CapabilityAxis.rhythmBpmCeilThroat: (280, 170, 0.47, _now),
      CapabilityAxis.rhythmBpmCeilFull: (280, 140, 0.36, _now),
      CapabilityAxis.rhythmDepthMax: (4, 4, 0.65, _now),
      CapabilityAxis.rhythmMotionStreak: (450, 120, 0.99, _now),
      CapabilityAxis.holdThroatStreak: (110, 115, 0.99, _now),
      CapabilityAxis.holdFullStreak: (80, 56, 0.86, holdFullSeen),
      CapabilityAxis.biffleStreak: (70, 55, 0.80, biffleSeen),
      CapabilityAxis.biffleBpmMax: (280, 280, 0.60, biffleSeen),
    };

CapabilityProfile _profile(Map<CapabilityAxis, _Ax> axes) => CapabilityProfile({
      for (final e in axes.entries)
        e.key: CapabilityAxisState(
          best: e.value.$1,
          comfort: e.value.$2,
          successRate: e.value.$3,
          lastSeenSession: e.value.$4,
        ),
    });

Map<String, Object> _prefs(Map<CapabilityAxis, _Ax> axes) => {
      'cap.legacy_migrated': true,
      'cap.use_me_held_migrated': true,
      for (final e in axes.entries) ...{
        'cap.${e.key.storageKey}.best': e.value.$1,
        'cap.${e.key.storageKey}.comfort': e.value.$2,
        'cap.${e.key.storageKey}.sr': e.value.$3,
        'cap.${e.key.storageKey}.seen': e.value.$4,
      },
    };

const Set<UnlockKey> _fondProuve = {
  UnlockKey.basics,
  UnlockKey.rhythmMidBasic,
  UnlockKey.holdHead,
  UnlockKey.holdMid,
  UnlockKey.throatHold,
  UnlockKey.fullHold,
  UnlockKey.throatPulse,
  UnlockKey.fullPulse,
  UnlockKey.finalHoldThroat,
  UnlockKey.finalHoldFull,
};

CareerGenerationResult _generate(int seed, CapabilityProfile profile) =>
    CareerSessionGenerator(seed: seed).generate(
      level: 20,
      bank: _bank(),
      lengthChoice: SessionLengthChoice.moyenne,
      includeHand: false,
      humiliationCareer: 300,
      obedience: 300,
      unlockedKeys: _fondProuve,
      capability: CapabilityInputs(profile: profile),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'hold.full.streak, confiance un cran sous les autres, est surchargée '
      'dès qu\'elle est la plus ancienne', () {
    final profile =
        _profile(_aguerrie(biffleSeen: _now, holdFullSeen: _now - 2));
    final picks = <CapabilityAxis?>[
      for (var i = 0; i < 300; i++)
        CapabilityClamps.pickOverloadAxis(
          profile: profile,
          ceilings: const {},
          rng: Random(i),
        ).axis,
    ];
    expect(picks, everyElement(CapabilityAxis.holdFullStreak),
        reason: 'axes tirés : ${picks.toSet()}');
  });

  test('mains coupées : le tirage pur écarte les axes des mains', () {
    final profile = _profile(_aguerrie());
    for (var i = 0; i < 300; i++) {
      final pick = CapabilityClamps.pickOverloadAxis(
        profile: profile,
        ceilings: const {},
        rng: Random(i),
        includeHand: false,
      );
      expect(CapabilityClamps.handAxes, isNot(contains(pick.axis)));
    }
  });

  test('mains coupées : aucun défi sur un axe des mains', () async {
    SharedPreferences.setMockInitialValues({});
    final profile = _profile({
      CapabilityAxis.biffleStreak: (70, 55, 0.99, _now - 10),
      CapabilityAxis.biffleBpmMax: (280, 280, 0.99, _now - 10),
    });
    for (var i = 0; i < 30; i++) {
      final ch = await ChallengeService().buildForSession(
        profile: profile,
        ceilings: const {},
        excludeAxes: const {},
        rng: Random(i),
        isTutorial: false,
        maxChallengeDurationSeconds: 60,
        includeHand: false,
      );
      expect(CapabilityClamps.handAxes, isNot(contains(ch?.axis)));
    }
  });

  test('mains coupées : la séance ne surcharge jamais un axe biffle', () {
    final profile = _profile(_aguerrie());
    final picks = <CapabilityAxis?>[
      for (var seed = 0; seed < 40; seed++)
        _generate(seed, profile).overloadAxis,
    ];
    expect(picks.whereType<CapabilityAxis>(), isNotEmpty, reason: 'témoin');
    expect(
        picks,
        isNot(anyOf(contains(CapabilityAxis.biffleStreak),
            contains(CapabilityAxis.biffleBpmMax))),
        reason: 'axes surchargés : $picks');
  });

  test(
      'la plus ancienne, surchargée sur la tenue au fond, elle tient au-delà : '
      'le comfort monte', () async {
    final axes = _aguerrie(holdFullSeen: _now - 2);
    final profile = _profile(axes);
    CareerGenerationResult? hit;
    for (var seed = 0; seed < 200 && hit == null; seed++) {
      final r = _generate(seed, profile);
      if (r.overloadAxis == CapabilityAxis.holdFullStreak) hit = r;
    }
    expect(hit, isNotNull,
        reason: 'aucune des 200 graines ne surcharge hold.full.streak');

    final comfort = axes[CapabilityAxis.holdFullStreak]!.$2;
    final holds = [
      for (final s in hit!.session.steps)
        if (!s.isTextOnly &&
            (s.mode ?? hit.session.defaultMode) == SessionMode.hold &&
            s.to == Position.full)
          s.duration ?? 0,
    ];
    expect(holds, isNotEmpty, reason: 'témoin : une tenue au fond est jouée');
    final longest = holds.reduce(max);
    expect(longest, greaterThan(comfort * CapabilityRegulator.kOvershootMargin),
        reason: 'tenues au fond proposées : $holds (comfort $comfort)');

    SharedPreferences.setMockInitialValues(_prefs(axes));
    final tracker = CapabilityTracker()
      ..onSessionStart()
      ..onStepApplied(mode: SessionMode.hold, to: Position.full);
    for (var t = 0; t < longest; t++) {
      tracker.onTickSecond(swallowMode: SwallowMode.allowed);
    }
    await CapabilityService()
        .commit(tracker.finalizeReport(), sessionIndex: _now + 1);
    final after = await CapabilityService().snapshotProfile();
    expect(
        after.comfortOf(CapabilityAxis.holdFullStreak), greaterThan(comfort));
  });
}
