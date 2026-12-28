import 'dart:ui' show Locale;

import 'package:beat_bitch/career/models/career_generation_inputs.dart';
import 'package:beat_bitch/career/services/generation/career_session_generator.dart';
import 'package:beat_bitch/models/punishment.dart';
import 'package:beat_bitch/services/capability_service.dart';
import 'package:beat_bitch/services/punishment_loader.dart';
import 'package:flutter_test/flutter_test.dart';

Punishment _punishment(String id, SessionStep step) => Punishment(
      id: id,
      name: id,
      durationSeconds: 12,
      steps: [step, const SessionStep(time: 6, text: 'encaisse')],
    );

final _superficiel = _punishment(
  'superficiel',
  const SessionStep(
    time: 0,
    text: 'vite',
    mode: SessionMode.rhythm,
    from: Position.tip,
    to: Position.head,
    bpm: 100,
  ),
);
final _cadence = _punishment(
  'cadence',
  const SessionStep(
    time: 0,
    text: 'cadence',
    mode: SessionMode.rhythm,
    from: Position.head,
    to: Position.throat,
    bpm: 125,
  ),
);
final _tenue = _punishment(
  'tenue',
  const SessionStep(
    time: 0,
    text: 'tenue',
    mode: SessionMode.hold,
    to: Position.throat,
    duration: 8,
  ),
);
final _biffle = _punishment(
  'biffle',
  const SessionStep(
    time: 0,
    text: 'biffle',
    mode: SessionMode.biffle,
    bpm: 140,
  ),
);
final _pool = [_superficiel, _cadence, _tenue, _biffle];

CapabilityProfile _profile(Map<CapabilityAxis, double> comforts) =>
    CapabilityProfile({
      for (final e in comforts.entries)
        e.key: CapabilityAxisState(best: e.value, comfort: e.value),
    });

List<String> _playable({
  Set<UnlockKey>? unlocks,
  CapabilityProfile? profile,
  Map<CapabilityAxis, double> ceilings = const {},
  bool includeHand = true,
}) =>
    CareerSessionGenerator(seed: 1)
        .playablePunishments(
          _pool,
          level: 1,
          unlockedKeys: unlocks ?? UnlockKey.values.toSet(),
          capability: CapabilityInputs(
            profile: profile,
            sessionCeilings: ceilings,
          ),
          includeHand: includeHand,
        )
        .map((p) => p.id)
        .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('basics seul : seul le geste sans clé reste jouable', () {
    expect(_playable(unlocks: {UnlockKey.basics}), ['superficiel']);
  });

  test('chaque clé ouvre son geste', () {
    expect(
      _playable(unlocks: {
        UnlockKey.basics,
        UnlockKey.throatPulse,
        UnlockKey.throatHold,
      }),
      ['superficiel', 'cadence', 'tenue'],
    );
    expect(
      _playable(unlocks: {UnlockKey.basics, UnlockKey.biffleBasic}),
      ['superficiel', 'biffle'],
    );
  });

  test('sans déblocages enregistrés (mode hérité) rien n\'est filtré', () {
    expect(_playable(unlocks: const {}), hasLength(_pool.length));
  });

  test('un plafond de BPM prouvé écarte le rythme qui le dépasse', () {
    final plafond = _profile({CapabilityAxis.rhythmBpmCeilThroat: 100});
    expect(_playable(profile: plafond), isNot(contains('cadence')));
    final large = _profile({CapabilityAxis.rhythmBpmCeilThroat: 130});
    expect(_playable(profile: large), contains('cadence'));
  });

  test('un streak de tenue prouvé écarte la tenue qui le dépasse', () {
    final court = _profile({CapabilityAxis.holdThroatStreak: 5});
    expect(_playable(profile: court), isNot(contains('tenue')));
    final long = _profile({CapabilityAxis.holdThroatStreak: 10});
    expect(_playable(profile: long), contains('tenue'));
  });

  test('un plafond figé par un FAIL de la séance écarte la tenue', () {
    final long = _profile({CapabilityAxis.holdThroatStreak: 10});
    expect(
      _playable(profile: long, ceilings: {CapabilityAxis.holdThroatStreak: 5}),
      isNot(contains('tenue')),
    );
  });

  test('main désactivée : le biffle est écarté', () {
    expect(_playable(includeHand: false), isNot(contains('biffle')));
    expect(_playable(), contains('biffle'));
  });

  test('profil sans boules : la mini-punition qui les lèche est écartée', () {
    final boules = _punishment(
      'boules',
      const SessionStep(
        time: 0,
        text: 'lèche',
        mode: SessionMode.lick,
        from: Position.full,
        to: Position.balls,
        bpm: 55,
      ),
    );
    List<Punishment> playable({required bool hasBalls}) =>
        CareerSessionGenerator(seed: 1).playablePunishments(
          [boules],
          level: 8,
          unlockedKeys: UnlockKey.values.toSet(),
          capability: const CapabilityInputs(),
          anatomy: AnatomyProfile(hasBalls: hasBalls),
        );
    expect(playable(hasBalls: true), [boules]);
    expect(playable(hasBalls: false), isEmpty);
  });

  test('un step sans mode mais qui porte une cible n\'est pas jouable', () {
    final p = _punishment(
      'sans_mode',
      const SessionStep(time: 0, text: 'x', to: Position.full),
    );
    final r = CareerSessionGenerator(seed: 1).playablePunishments(
      [p],
      level: 1,
      unlockedKeys: {UnlockKey.basics},
      capability: const CapabilityInputs(),
    );
    expect(r, isEmpty);
  });

  test(
      'le vrai pool, dans chaque langue : basics seul ne laisse que '
      'mini_bout', () async {
    for (final lang in const ['fr', 'en', 'de', 'es']) {
      final bundle = await PunishmentLoader().load(locale: Locale(lang));
      final playable = CareerSessionGenerator(seed: 1).playablePunishments(
        bundle.miniPunishments,
        level: 1,
        unlockedKeys: {UnlockKey.basics},
        capability: const CapabilityInputs(),
      );
      expect(playable.map((p) => p.id).toList(), ['mini_bout'], reason: lang);
    }
  });
}
