import 'dart:ui' show Locale;

import 'package:beat_bitch/career/models/career_generation_inputs.dart';
import 'package:beat_bitch/career/models/phrase_bank.dart';
import 'package:beat_bitch/career/services/generation/career_session_generator.dart';
import 'package:beat_bitch/models/punishment.dart';
import 'package:beat_bitch/services/capability_service.dart';
import 'package:beat_bitch/services/punishment_loader.dart';
import 'package:flutter_test/flutter_test.dart';

const _basics = [UnlockKey.basics];
const _niveau3 = [
  ..._basics,
  UnlockKey.rhythmMidBasic,
  UnlockKey.lickFull,
  UnlockKey.holdMid,
  UnlockKey.begLibre,
  UnlockKey.biffleBasic,
];
const _niveau5 = [..._niveau3, UnlockKey.throatHold, UnlockKey.throatPulse];
const _niveau8 = [..._niveau5, UnlockKey.fullHold, UnlockKey.fullPulse];

const _unlocksByLevel = <int, List<UnlockKey>>{
  1: _basics,
  3: _niveau3,
  5: _niveau5,
  8: _niveau8,
};

const _unlockLevel = <String, int>{
  'mini_bout': 1,
  'mini_lick_lent': 3,
  'mini_biffle': 3,
  'mini_cadence': 5,
  'mini_hold_gorge': 5,
  'mini_gorge': 8,
};

const _sessionsPerLevel = 20;

List<PhraseEntry> _phrases(String t) => [PhraseEntry(text: t)];

PhraseBank _bank() => PhraseBank(
      byMode: {
        for (final m in SessionMode.values)
          m: {
            'soft': _phrases('s'),
            'medium': _phrases('m'),
            'hard': _phrases('h'),
            'finale': _phrases('f'),
          },
      },
      congrats: _phrases('bravo'),
      intros: _phrases('intro'),
    );

/// Maximum atteint par séance sur chaque axe, une valeur par séance qui le touche.
Map<CapabilityAxis, List<double>> _maximaPerSession(int level) {
  final byAxis = <CapabilityAxis, List<double>>{};
  for (var seed = 1; seed <= _sessionsPerLevel; seed++) {
    final session = CareerSessionGenerator(seed: seed)
        .generate(
          level: level,
          bank: _bank(),
          durationSeconds: 900,
          unlockedKeys: _unlocksByLevel[level]!.toSet(),
        )
        .session;
    final maxima = <CapabilityAxis, double>{};
    void reach(CapabilityAxis axis, num? value) {
      if (value == null) return;
      final v = value.toDouble();
      if (v > (maxima[axis] ?? double.negativeInfinity)) maxima[axis] = v;
    }

    for (final s in session.steps) {
      final (mode, from, to) = (s.mode, s.from, s.to);
      final bpm = [s.bpm, s.bpmEnd]
          .nonNulls
          .fold<int?>(null, (best, v) => best == null || v > best ? v : best);
      if (mode == SessionMode.rhythm && to != null) {
        reach(CapabilityAxis.rhythmDepthMax, to.index);
        if (to.index <= Position.mid.index) {
          reach(CapabilityAxis.rhythmBpmCeilShallow, bpm);
        } else if (to == Position.throat) {
          reach(CapabilityAxis.rhythmBpmCeilThroat, bpm);
          if (from != null && from.index <= Position.mid.index) {
            reach(CapabilityAxis.gorgeCrossingsBpmThroat, bpm);
          }
        } else {
          reach(CapabilityAxis.rhythmBpmCeilFull, bpm);
        }
      } else if (mode == SessionMode.hold && to == Position.throat) {
        reach(CapabilityAxis.holdThroatStreak, s.duration);
        reach(CapabilityAxis.gorgeApneeStreak, s.duration);
      } else if (mode == SessionMode.biffle) {
        reach(CapabilityAxis.biffleBpmMax, bpm);
      }
    }
    maxima.forEach((axis, v) => (byAxis[axis] ??= []).add(v));
  }
  return byAxis;
}

double _quantile(List<double> values, double q) {
  final sorted = [...values]..sort();
  return sorted[((sorted.length - 1) * q).round()];
}

CapabilityProfile _profile(
  Map<CapabilityAxis, List<double>> maxima,
  double quantile,
) =>
    CapabilityProfile({
      for (final e in maxima.entries)
        e.key: CapabilityAxisState(
          best: _quantile(e.value, quantile),
          comfort: _quantile(e.value, quantile),
        ),
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final maximaByLevel = <int, Map<CapabilityAxis, List<double>>>{};
  late List<Punishment> minis;

  setUpAll(() async {
    final bundle = await PunishmentLoader().load(locale: const Locale('fr'));
    minis = bundle.miniPunishments;
    for (final level in _unlocksByLevel.keys) {
      maximaByLevel[level] = _maximaPerSession(level);
    }
  });

  List<String> playable(int level, double quantile) =>
      CareerSessionGenerator(seed: 1)
          .playablePunishments(
            minis,
            level: level,
            unlockedKeys: _unlocksByLevel[level]!.toSet(),
            capability: CapabilityInputs(
              profile: _profile(maximaByLevel[level]!, quantile),
            ),
          )
          .map((p) => p.id)
          .toList();

  test('niveau 1 : la séance la plus faible laisse une mini-punition jouable',
      () {
    expect(playable(1, 0), isNotEmpty);
  });

  test('chaque niveau garde une mini-punition au premier quartile', () {
    for (final level in _unlocksByLevel.keys) {
      expect(playable(level, 0.25), isNotEmpty, reason: 'niveau $level');
    }
  });

  test('chaque mini-punition passe au niveau où son geste se débloque', () {
    final missing = [
      for (final e in _unlockLevel.entries)
        if (!playable(e.value, 0.5).contains(e.key))
          '${e.key} (niveau ${e.value})',
    ];
    expect(missing, isEmpty);
  });
}
