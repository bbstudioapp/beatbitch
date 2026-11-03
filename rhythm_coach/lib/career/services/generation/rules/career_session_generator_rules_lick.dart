import 'dart:math';

import 'package:beat_bitch/career/services/generation/career_session_generator.dart';

class LickRules extends ModeRules {
  const LickRules();

  static const double kBallsShare = 0.10;

  static (Position, Position)? _versLesBoules(GenFacadeSurface gen) =>
      gen.config.anatomy.hasBalls &&
              gen.state.unlockedKeys.contains(UnlockKey.lickBalls) &&
              gen.rng.nextDouble() < kBallsShare
          ? (Position.throat, Position.balls)
          : null;

  @override
  String? phraseTierFor(StepDraft draft) =>
      draft.to == Position.balls ? 'balls' : null;

  @override
  Set<ModeSemanticRole> get roles => const {
        ModeSemanticRole.burstFallback,
        ModeSemanticRole.recoveryDegradeFallback,
      };

  @override
  ({double min, double max})? difficultyRange(DifficultyCtx ctx) =>
      (min: 0.0, max: 0.30);

  @override
  StepType classify(Position? to) => StepType.langue;

  @override
  bool get isRhythmic => true;

  @override
  bool get isFlow => true;

  @override
  double baseWeight(SpecializationAllocation spec) =>
      0.6 + 0.70 * spec.pointsIn(SpecializationBranch.sloppy);

  @override
  double delta(StepDraft draft, double progress, CareerLevel cfg) {
    final dur = draft.duration ?? 0;
    final bpm = draft.bpm ?? 60;
    if (bpm <= 60) {
      final regen = StaminaModel.lerp(
        1.0,
        cfg.regenEndMultiplier,
        progress,
      );
      return dur * 1.2 * regen;
    }
    final depth = StaminaModel.positionDepth(draft.from, draft.to);
    return -depth * dur / 8.0;
  }

  @override
  UnlockKey? unlockKeyFor(StepDraft draft) {
    if (draft.from == Position.balls || draft.to == Position.balls) {
      return UnlockKey.lickBalls;
    }
    if (draft.to == Position.full) return UnlockKey.lickFull;
    return null;
  }

  @override
  StepDraft? tryDegrade(StepDraft draft) =>
      tryDescendToWithGuard(draft) ?? tryDescendFrom(draft);

  @override
  StepDraft build(DraftCtx ctx) {
    final sloppyPts = ctx.gen.config.pts(SpecializationBranch.sloppy);
    final lickBpmScore = sloppyPts > 0 ? max(ctx.bpmScore, 0.3) : ctx.bpmScore;
    final bpm = StaminaModel.lerp(55.0, 80.0, lickBpmScore).round();
    final (from, to) =
        _versLesBoules(ctx.gen) ?? ctx.gen.sampleFromToForLick(ctx.ampScore);
    final dur = ctx.gen.config.scaleDuration(
      StaminaModel.lerp(10.0, 25.0, ctx.durScore),
      enduranceFactor: 0.04,
    );
    return StepDraft(
      mode: SessionMode.lick,
      bpm: bpm,
      from: from,
      to: to,
      duration: dur,
    );
  }

  @override
  bool isRecoveryCandidate(RecoveryAvailability a) => true;

  @override
  StepDraft buildRecovery(RecoveryCtx ctx) {
    final (from, to) = _versLesBoules(ctx.gen) ?? ctx.gen.sampleFromTo(0.3);
    return StepDraft(
      mode: SessionMode.lick,
      bpm: ctx.bpm,
      from: from,
      to: to,
      duration: ctx.duration,
    );
  }

  @override
  List<PostFinalVariant> postFinalVariants(PostFinalCtx ctx) => [
        PostFinalVariant(
          req: 35.0,
          blocked: ctx.finalMode == SessionMode.lick ||
              ctx.isModeForbidden(SessionMode.lick),
          draft: StepDraft(
            mode: SessionMode.lick,
            bpm: ctx.bpm,
            from: Position.tip,
            to: Position.head,
            duration: ctx.duration,
          ),
        ),
      ];

  @override
  List<FinalVariant> finalVariants(FinalCtx ctx) {
    final out = <FinalVariant>[
      const FinalVariant(
        req: 8.0,
        gate: UnlockKey.finalLickTipHead,
        draft: StepDraft(
          mode: SessionMode.lick,
          bpm: 60,
          from: Position.tip,
          to: Position.head,
          duration: 16,
        ),
      ),
    ];
    if (ctx.anatomy.hasBalls) {
      out.add(const FinalVariant(
        req: 17.0,
        gate: UnlockKey.lickBalls,
        draft: StepDraft(
          mode: SessionMode.lick,
          bpm: 55,
          from: Position.full,
          to: Position.balls,
          duration: 16,
        ),
      ));
    }
    return out;
  }

  @override
  int? amplitudeDiversifyCeiling(GenFacadeSurface gen) => Position.full.index;

  @override
  String? pickPostFinalText(PhraseBank bank, Random rng) =>
      bank.pickPostFinalLick(rng);

  @override
  int? get introPriority => 2;

  @override
  StepDraft buildIntroStep(IntroCtx ctx) => StepDraft(
        mode: SessionMode.lick,
        bpm: ctx.bpm,
        from: ctx.from,
        to: ctx.to,
        duration: ctx.duration,
      );

  @override
  List<StepDraft> firstStepVariants(IntroStandardCtx ctx) => const [
        StepDraft(
          mode: SessionMode.lick,
          bpm: 60,
          from: Position.tip,
          to: Position.head,
          duration: 20,
        ),
      ];
}
