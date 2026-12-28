import 'package:beat_bitch/career/services/generation/career_session_generator.dart';

class SuckleRules extends ModeRules {
  const SuckleRules();

  @override
  StepType classify(Position? to) => StepType.bouche;

  @override
  ({double min, double max})? difficultyRange(DifficultyCtx ctx) {
    // `unlockedKeys` vide = mode hérité, pas « rien de débloqué ».
    final canSuckle = ctx.unlockedKeys.isEmpty ||
        ctx.unlockedKeys.contains(UnlockKey.suckleHead);
    if (!canSuckle) return null;
    return (min: 0.0, max: double.infinity);
  }

  @override
  double baseWeight(SpecializationAllocation spec) =>
      0.6 +
      0.40 * spec.pointsIn(SpecializationBranch.sloppy) +
      0.15 * spec.pointsIn(SpecializationBranch.obeissance);

  @override
  double delta(StepDraft draft, double progress, CareerLevel cfg) {
    final dur = draft.duration ?? 0;
    final pos = draft.to ?? draft.from;
    if (pos == Position.head) return -0.30 * dur;
    if (pos == Position.balls) return -0.15 * dur;
    return 0.0;
  }

  @override
  UnlockKey? unlockKeyFor(StepDraft draft) {
    if (draft.from == Position.balls || draft.to == Position.balls) {
      return UnlockKey.suckleBalls;
    }
    return UnlockKey.suckleHead;
  }

  @override
  StepDraft build(DraftCtx ctx) {
    final dur = ctx.gen.config.scaleDuration(
      StaminaModel.lerp(8.0, 18.0, ctx.durScore),
      enduranceFactor: 0.04,
    );
    final ballsAllowed = ctx.gen.config.anatomy.hasBalls &&
        (ctx.gen.state.unlockedKeys.isEmpty
            ? ctx.gen.config.maxDepthIndex >= Position.balls.index
            : ctx.gen.state.unlockedKeys.contains(UnlockKey.suckleBalls));
    final to = (ballsAllowed && ctx.gen.rng.nextDouble() < 0.30)
        ? Position.balls
        : Position.head;
    return StepDraft(
      mode: SessionMode.suckle,
      bpm: null,
      from: null,
      to: to,
      duration: dur,
    );
  }
}
