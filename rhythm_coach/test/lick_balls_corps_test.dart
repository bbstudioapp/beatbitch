import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:beat_bitch/career/models/career_generation_inputs.dart';
import 'package:beat_bitch/career/models/phrase_bank.dart';
import 'package:beat_bitch/career/services/coach_loader.dart';
import 'package:beat_bitch/career/services/phrase_bank_loader.dart';
import 'package:beat_bitch/career/services/generation/career_session_generator.dart';
import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/services/capability_service.dart';
import 'package:flutter_test/flutter_test.dart';

List<PhraseEntry> _p(List<String> texts) =>
    texts.map((t) => PhraseEntry(text: t)).toList();

const String _texteBoules = 'boules';

PhraseBank _bank() => PhraseBank(
      byMode: {
        for (final m in SessionMode.values)
          m: {
            'soft': _p(['s']),
            'medium': _p(['m']),
            'hard': _p(['h']),
            'boost': _p(['b']),
            'finale': _p(['f']),
            if (m == SessionMode.lick) 'balls': _p([_texteBoules]),
          },
      },
      congrats: _p(['bravo']),
      intros: _p(['intro']),
    );

CapabilityAxisState _st(double comfort, double sr) => CapabilityAxisState(
    best: comfort, comfort: comfort, successRate: sr, lastSeenSession: 60);

final _aFond = CapabilityProfile({
  CapabilityAxis.rhythmDepthMax: _st(4, 0.65),
  CapabilityAxis.rhythmMotionStreak: _st(120, 0.99),
  CapabilityAxis.holdThroatStreak: _st(115, 0.99),
  CapabilityAxis.holdFullStreak: _st(56, 0.86),
  CapabilityAxis.gorgeApneeStreak: _st(102, 0.97),
  CapabilityAxis.gorgeEngagementStreak: _st(120, 0.98),
});

const _sloppy = SpecializationAllocation(lastRespecMs: null, points: {
  SpecializationBranch.sloppy: 5,
});

List<String> _poolBoules(String fichier) {
  final data = jsonDecode(File('assets/career/$fichier').readAsStringSync())
      as Map<String, dynamic>;
  return PhraseEntry.listFromJson(
          (data['lick'] as Map<String, dynamic>)['balls'])
      .map((e) => e.text)
      .toList();
}

const _fichiers = {
  'fr': 'phrases.json',
  'en': 'phrases_en.json',
  'es': 'phrases_es.json',
  'de': 'phrases_de.json',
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
  UnlockKey.lickFull,
};

typedef _Corps = ({List<SessionStep> licks, List<SessionStep> versBoules});

List<Session> _seances({
  required bool hasBalls,
  required Set<UnlockKey> unlocks,
  int seances = 40,
  PhraseBank? bank,
}) =>
    [
      for (var seed = 0; seed < seances; seed++)
        CareerSessionGenerator(seed: seed)
            .generate(
              level: 20,
              bank: bank ?? _bank(),
              lengthChoice: SessionLengthChoice.moyenne,
              includeHand: false,
              humiliationCareer: 300,
              obedience: 300,
              unlockedKeys: unlocks,
              anatomy: AnatomyProfile(hasBalls: hasBalls),
              capability: CapabilityInputs(profile: _aFond),
            )
            .session,
    ];

_Corps _corps({
  required bool hasBalls,
  required Set<UnlockKey> unlocks,
  int seances = 40,
  PhraseBank? bank,
}) {
  final licks = <SessionStep>[];
  final versBoules = <SessionStep>[];
  for (final session in _seances(
      hasBalls: hasBalls, unlocks: unlocks, seances: seances, bank: bank)) {
    for (final s in session.steps) {
      if (s.isTextOnly || s.time == session.finalStepTime) continue;
      if ((s.mode ?? session.defaultMode) != SessionMode.lick) continue;
      licks.add(s);
      if (s.from == Position.balls || s.to == Position.balls) versBoules.add(s);
    }
  }
  return (licks: licks, versBoules: versBoules);
}

List<String> _empreintes(List<Session> seances) => [
      for (final session in seances)
        session.steps
            .map((s) => '${s.time} ${s.mode} ${s.bpm} ${s.from} ${s.to} '
                '${s.duration} ${s.text} ${s.moves.length}')
            .join(';'),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'à full, débloqué, hasBalls : un lick vers les boules hors tenue est '
      'tiré', () {
    final c =
        _corps(hasBalls: true, unlocks: {..._fondProuve, UnlockKey.lickBalls});
    expect(c.versBoules, isNotEmpty,
        reason: '${c.licks.length} licks de corps, aucun vers les boules');
  });

  test('le lick vers les boules fait 5 à 15 % des licks de corps', () {
    final c =
        _corps(hasBalls: true, unlocks: {..._fondProuve, UnlockKey.lickBalls});
    expect(c.versBoules.length / c.licks.length, inInclusiveRange(0.05, 0.15),
        reason: '${c.versBoules.length} sur ${c.licks.length}');
  });

  test('hasBalls false : débloquer lick_balls ne change aucune séance', () {
    expect(
      _empreintes(_seances(
          hasBalls: false, unlocks: {..._fondProuve, UnlockKey.lickBalls})),
      _empreintes(_seances(hasBalls: false, unlocks: _fondProuve)),
    );
  });

  test('sans le déblocage lick_balls : hasBalls ne change aucune séance', () {
    expect(
      _empreintes(_seances(hasBalls: true, unlocks: _fondProuve)),
      _empreintes(_seances(hasBalls: false, unlocks: _fondProuve)),
    );
  });

  test('le lick vers les boules du corps dit une phrase sur les boules', () {
    final c =
        _corps(hasBalls: true, unlocks: {..._fondProuve, UnlockKey.lickBalls});
    final textes = [
      for (final s in c.versBoules)
        if (s.text.isNotEmpty) s.text,
    ];
    expect(textes, isNotEmpty, reason: 'témoin');
    expect(textes, everyElement(_texteBoules));
  });

  test('hasBalls false : aucun lick vers les boules', () {
    final c =
        _corps(hasBalls: false, unlocks: {..._fondProuve, UnlockKey.lickBalls});
    expect(c.licks, isNotEmpty, reason: 'témoin');
    expect(c.versBoules, isEmpty);
  });

  test('sans le déblocage lick_balls : aucun lick vers les boules', () {
    final c = _corps(hasBalls: true, unlocks: _fondProuve);
    expect(c.licks, isNotEmpty, reason: 'témoin');
    expect(c.versBoules, isEmpty);
  });

  test('hors carrière (aucun déblocage) : aucun lick vers les boules', () {
    final c = _corps(hasBalls: true, unlocks: const {});
    expect(c.licks, isNotEmpty, reason: 'témoin');
    expect(c.versBoules, isEmpty);
  });

  test(
      'les 4 langues ont des phrases de lick sur les boules, sans verbe de '
      'tenue', () {
    final tenue = RegExp(
        r'\b(tiens|tient|tenir|maintiens|hold|holding|halten|halte|halt|'
        r'aguanta|mantén|manten)\b',
        caseSensitive: false,
        unicode: true);
    for (final f in _fichiers.values) {
      final pool = _poolBoules(f);
      expect(pool, isNotEmpty, reason: f);
      for (final texte in pool) {
        expect(tenue.hasMatch(texte), isFalse, reason: '$f : $texte');
      }
    }
  });

  test(
      'avec les vraies banques des 8 coachs, dans les 4 langues, le lick vers '
      'les boules dit une phrase du pool boules', () async {
    for (final e in _fichiers.entries) {
      final locale = Locale(e.key);
      final pool = _poolBoules(e.value);
      final globale = await PhraseBankLoader().load(locale: locale);
      final coachs = await CoachLoader().load(locale: locale);
      var dites = 0;
      for (final coach in coachs) {
        final c = _corps(
          hasBalls: true,
          unlocks: {..._fondProuve, UnlockKey.lickBalls},
          seances: 12,
          bank: coach.toPhraseBank(fallback: globale, specialization: _sloppy),
        );
        for (final s in c.versBoules) {
          if (s.text.isEmpty) continue;
          dites++;
          expect(pool, contains(s.text), reason: '${e.key} ${coach.id}');
        }
      }
      expect(dites, greaterThan(0), reason: 'témoin ${e.key}');
    }
  });
}
