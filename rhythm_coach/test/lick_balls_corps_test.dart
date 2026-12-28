import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show Locale;

import 'package:beat_bitch/career/models/career_generation_inputs.dart';
import 'package:beat_bitch/career/models/phrase_bank.dart';
import 'package:beat_bitch/career/services/coach_loader.dart';
import 'package:beat_bitch/career/services/phrase_bank_loader.dart';
import 'package:beat_bitch/career/services/generation/career_session_generator.dart';
import 'package:beat_bitch/career/services/generation/rules/career_session_generator_rules_lick.dart';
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

class _RngEspion implements Random {
  _RngEspion(this._rng);
  final Random _rng;
  int tirages = 0;

  @override
  double nextDouble() {
    tirages++;
    return _rng.nextDouble();
  }

  @override
  int nextInt(int max) {
    tirages++;
    return _rng.nextInt(max);
  }

  @override
  bool nextBool() {
    tirages++;
    return _rng.nextBool();
  }
}

class _GenEspion implements GenFacadeSurface {
  _GenEspion(this._gen, this.rng);
  final GenFacadeSurface _gen;
  @override
  final Random rng;

  @override
  SessionConfig get config => _gen.config;
  @override
  SessionRuntimeState get state => _gen.state;
  @override
  RhythmChainTracker get rhythmChain => _gen.rhythmChain;
  @override
  int milestoneHoldCeilingIdx() => _gen.milestoneHoldCeilingIdx();
  @override
  int milestoneRhythmCeilingIdx() => _gen.milestoneRhythmCeilingIdx();
  @override
  (Position, Position) sampleFromTo(double ampScore,
          {bool capByDepth = true}) =>
      _gen.sampleFromTo(ampScore, capByDepth: capByDepth);
  @override
  (Position, Position) sampleFromToForHand(double ampScore) =>
      _gen.sampleFromToForHand(ampScore);
  @override
  (Position, Position) sampleFromToForLick(double ampScore) =>
      _gen.sampleFromToForLick(ampScore);
  @override
  Position pickHoldPosition(double ampScore) => _gen.pickHoldPosition(ampScore);
  @override
  Position? pickBegPosition(double ampScore) => _gen.pickBegPosition(ampScore);
  @override
  StepDraft? maybePickBegWithChain(
          {required Position? to, required int obPts}) =>
      _gen.maybePickBegWithChain(to: to, obPts: obPts);
  @override
  int capRhythmDurationByPulses(int dur, int bpm, Position? to) =>
      _gen.capRhythmDurationByPulses(dur, bpm, to);
}

class _LickEspion extends LickRules {
  int builds = 0;
  int tirages = 0;

  T _espionne<T>(GenFacadeSurface gen, T Function(GenFacadeSurface) f) {
    builds++;
    final rng = _RngEspion(gen.rng);
    final out = f(_GenEspion(gen, rng));
    tirages += rng.tirages;
    return out;
  }

  @override
  StepDraft build(DraftCtx ctx) => _espionne(
      ctx.gen,
      (g) => super.build(DraftCtx(
          bpmScore: ctx.bpmScore,
          ampScore: ctx.ampScore,
          durScore: ctx.durScore,
          gen: g)));

  @override
  StepDraft buildRecovery(RecoveryCtx ctx) => _espionne(
      ctx.gen,
      (g) => super.buildRecovery(
          RecoveryCtx(gen: g, bpm: ctx.bpm, duration: ctx.duration)));
}

_LickEspion _espionnerLick(
    {required bool hasBalls, required Set<UnlockKey> unlocks}) {
  final lick = _LickEspion();
  for (var seed = 0; seed < 20; seed++) {
    CareerSessionGenerator(
      seed: seed,
      rules: {...defaultModeRulesRegistry, SessionMode.lick: lick},
    ).generate(
      level: 20,
      bank: _bank(),
      lengthChoice: SessionLengthChoice.moyenne,
      includeHand: false,
      humiliationCareer: 300,
      obedience: 300,
      unlockedKeys: unlocks,
      anatomy: AnatomyProfile(hasBalls: hasBalls),
      capability: CapabilityInputs(profile: _aFond),
    );
  }
  return lick;
}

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

  test('hasBalls false ou sans lick_balls : le geste ne consomme aucun tirage',
      () {
    final temoin = _espionnerLick(
        hasBalls: true, unlocks: {..._fondProuve, UnlockKey.lickBalls});
    expect(temoin.tirages, greaterThan(0), reason: 'témoin');

    for (final (hasBalls, unlocks) in [
      (false, {..._fondProuve, UnlockKey.lickBalls}),
      (true, _fondProuve),
    ]) {
      final lick = _espionnerLick(hasBalls: hasBalls, unlocks: unlocks);
      expect(lick.builds, greaterThan(0), reason: 'aucun lick construit');
      expect(lick.tirages, 0,
          reason: 'hasBalls=$hasBalls, '
              'lick_balls=${unlocks.contains(UnlockKey.lickBalls)}');
    }
  });
}
