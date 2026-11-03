import 'dart:math';

import '../../../models/anatomy_profile.dart';
import '../../../models/final_category.dart';
import '../../../models/session.dart';
import '../../../models/session_step.dart';
import '../../../services/capability_axis.dart';
import '../../models/career_level.dart';
import '../../models/phrase_bank.dart';
import '../../models/specialization.dart';
import '../../models/unlock_key.dart';
import 'capability_clamp_surface.dart';
import 'rhythm_chain_tracker.dart';
import 'session_config.dart';
import 'session_runtime_state.dart';
import 'step_draft.dart';
import 'step_type.dart';

abstract class GenFacadeSurface {
  SessionConfig get config;
  SessionRuntimeState get state;
  Random get rng;
  RhythmChainTracker get rhythmChain;

  int milestoneHoldCeilingIdx();
  int milestoneRhythmCeilingIdx();

  (Position, Position) sampleFromTo(double ampScore, {bool capByDepth = true});
  (Position, Position) sampleFromToForHand(double ampScore);
  (Position, Position) sampleFromToForLick(double ampScore);
  Position pickHoldPosition(double ampScore);
  Position? pickBegPosition(double ampScore);
  StepDraft? maybePickBegWithChain({
    required Position? to,
    required int obPts,
  });

  int capRhythmDurationByPulses(int dur, int bpm, Position? to);
}

class DraftCtx {
  const DraftCtx({
    required this.bpmScore,
    required this.ampScore,
    required this.durScore,
    required this.gen,
  });

  final double bpmScore;
  final double ampScore;
  final double durScore;
  final GenFacadeSurface gen;
}

class RecoveryAvailability {
  const RecoveryAvailability({
    required this.heritage,
    required this.unlockedKeys,
    required this.includeHand,
  });

  final bool heritage;
  final Set<UnlockKey> unlockedKeys;
  final bool includeHand;
}

class RecoveryCtx {
  const RecoveryCtx({
    required this.gen,
    required this.bpm,
    required this.duration,
  });

  final GenFacadeSurface gen;
  final int bpm;
  final int duration;
}

class PostFinalCtx {
  const PostFinalCtx({
    required this.finalMode,
    required this.bpm,
    required this.duration,
    required this.includeHand,
    required this.unlockedKeys,
    required this.holdCeilingIdx,
    required this.isModeForbidden,
  });

  final SessionMode finalMode;
  final int bpm;
  final int duration;
  final bool includeHand;
  final Set<UnlockKey> unlockedKeys;
  final int holdCeilingIdx;
  final bool Function(SessionMode) isModeForbidden;
}

class PostFinalVariant {
  const PostFinalVariant({
    required this.req,
    required this.blocked,
    required this.draft,
  });

  final double req;
  final bool blocked;
  final StepDraft draft;
}

class FinalCtx {
  const FinalCtx({
    required this.humilCap,
    required this.maxDepth,
    required this.finishMul,
    required this.level,
    required this.anatomy,
    required this.unlockedKeys,
    required this.includeHand,
    required this.endPts,
    required this.fastDur,
    required this.shortHoldDur,
    required this.handBaselineBpm,
    required this.biffleBpm,
  });

  final double humilCap;
  final int maxDepth;
  final double finishMul;
  final int level;
  final AnatomyProfile anatomy;
  final Set<UnlockKey> unlockedKeys;
  final bool includeHand;
  final int endPts;
  final int fastDur;
  final int shortHoldDur;

  // Pré-tirés : un tirage dans les rules changerait la séance à graine égale.
  final int? handBaselineBpm;
  final int? biffleBpm;
}

class FinalVariant {
  const FinalVariant({
    required this.req,
    required this.gate,
    required this.draft,
  });

  final double req;
  final UnlockKey? gate;
  final StepDraft draft;
}

class IntroCtx {
  const IntroCtx({
    required this.bpm,
    required this.from,
    required this.to,
    required this.duration,
  });

  final int bpm;
  final Position from;
  final Position to;
  final int duration;
}

class MiniWaveCtx {
  const MiniWaveCtx({required this.hasThroat});

  final bool hasThroat;
}

class SwallowCtx {
  const SwallowCtx({required this.rng});

  final Random rng;
}

class BreathRecoveryCtx {
  const BreathRecoveryCtx({
    required this.deficit,
    required this.progress,
    required this.cfg,
  });

  final double deficit;
  final double progress;
  final CareerLevel cfg;
}

class PostWaveBreathCtx {
  const PostWaveBreathCtx({
    required this.stamina,
    required this.progress,
    required this.cfg,
    required this.remainingSeconds,
  });

  final double stamina;
  final double progress;
  final CareerLevel cfg;
  final int remainingSeconds;
}

class FakeBreathCtx {
  const FakeBreathCtx({required this.rng});

  final Random rng;
}

class PreFinisherCtx {
  const PreFinisherCtx({
    required this.rng,
    required this.preFinisherTarget,
  });

  final Random rng;
  final Position preFinisherTarget;
}

class IntroStandardCtx {
  const IntroStandardCtx({required this.includeHand});

  final bool includeHand;
}

enum ModeSemanticRole {
  breath,
  swallowOrder,
  burstHumiliating,
  burstNeutral,
  burstFallback,
  miniWaveCore,
  preFinisherCore,
  postWaveBreath,
  recoveryFallback,
  staticHeld,
  mainLoopFallback,
  recoveryDegradeFallback,
}

class DifficultyCtx {
  const DifficultyCtx({
    required this.unlockedKeys,
    required this.includeHand,
    required this.lastType,
    required this.stepsOutsideBouche,
    required this.canChainRhythm,
  });

  final Set<UnlockKey> unlockedKeys;
  final bool includeHand;
  final StepType? lastType;
  final int stepsOutsideBouche;
  final bool canChainRhythm;
}

abstract class ModeRules {
  const ModeRules();

  Set<ModeSemanticRole> get roles => const {};

  List<StepDraft>? buildMiniWaveSegment(MiniWaveCtx ctx) => null;

  StepDraft? buildSwallowOrder(SwallowCtx ctx) => null;

  StepDraft? buildBreathRecovery(BreathRecoveryCtx ctx) => null;

  StepDraft? buildPostWaveBreath(PostWaveBreathCtx ctx) => null;

  StepDraft? buildFakeBreath(FakeBreathCtx ctx) => null;

  StepDraft? buildPreFinisher(PreFinisherCtx ctx) => null;

  bool get isRhythmic => false;

  bool get isFlow => false;

  ({double min, double max})? difficultyRange(DifficultyCtx ctx) => null;

  double baseWeight(SpecializationAllocation spec) => 1.0;

  double delta(StepDraft draft, double progress, CareerLevel cfg);

  StepType classify(Position? to);

  FinalCategory finalCategory(StepDraft draft) => FinalCategory.medium;

  UnlockKey? unlockKeyFor(StepDraft draft) => null;

  StepDraft clampToCapability(StepDraft draft, CapabilityClampSurface c) =>
      draft;

  StepDraft? tryDegrade(StepDraft draft) => null;

  StepDraft stripAfterSoft(StepDraft draft, List<SessionStep> steps) => draft;

  StepDraft build(DraftCtx ctx) {
    throw UnimplementedError(
      'ModeRules.build non implémenté pour $runtimeType',
    );
  }

  bool isRecoveryCandidate(RecoveryAvailability a) => false;

  StepDraft buildRecovery(RecoveryCtx ctx) {
    throw UnimplementedError(
      'ModeRules.buildRecovery non implémenté pour $runtimeType',
    );
  }

  List<PostFinalVariant> postFinalVariants(PostFinalCtx ctx) => const [];

  List<FinalVariant> finalVariants(FinalCtx ctx) => const [];

  int? amplitudeDiversifyCeiling(GenFacadeSurface gen) => null;

  bool isIntenseForFakeBreath(StepDraft draft) => false;

  String? pickPostFinalText(PhraseBank bank, Random rng) => null;

  String? phraseTierFor(StepDraft draft) => null;

  int? get introPriority => null;

  StepDraft buildIntroStep(IntroCtx ctx) {
    throw UnimplementedError(
      'ModeRules.buildIntroStep non implémenté pour $runtimeType',
    );
  }

  List<StepDraft> firstStepVariants(IntroStandardCtx ctx) => const [];
}

StepDraft? tryDescendToWithGuard(StepDraft d) {
  if (d.to == null || d.to!.index <= Position.head.index) return null;
  final newToIdx = d.to!.index - 1;
  final fromIdx = d.from?.index ?? -1;
  if (newToIdx <= fromIdx) return null;
  return StepDraft(
    mode: d.mode,
    bpm: d.bpm,
    from: d.from,
    to: Position.values[newToIdx],
    duration: d.duration,
    chainNext: d.chainNext,
  );
}

StepDraft? tryDescendFrom(StepDraft d) {
  if (d.from == null || d.from!.index <= Position.tip.index) return null;
  return StepDraft(
    mode: d.mode,
    bpm: d.bpm,
    from: Position.values[d.from!.index - 1],
    to: d.to,
    duration: d.duration,
    chainNext: d.chainNext,
  );
}

StepDraft clampHeldDuration(StepDraft draft, CapabilityClampSurface c) {
  var dur = draft.duration;
  final held = draft.to ?? draft.from;
  if (held != Position.throat && held != Position.full) return draft;
  final cap = _minNullable(
    c.capabilityCapFor(held == Position.throat
        ? CapabilityAxis.holdThroatStreak
        : CapabilityAxis.holdFullStreak),
    c.capabilityCapFor(CapabilityAxis.gorgeApneeStreak),
  );
  if (cap == null || dur == null || dur <= cap) return draft;
  dur = max(2, cap.floor());
  return StepDraft(
    mode: draft.mode,
    bpm: draft.bpm,
    bpmEnd: draft.bpmEnd,
    from: draft.from,
    to: draft.to,
    duration: dur,
    chainNext: draft.chainNext,
  );
}

double? _minNullable(double? a, double? b) {
  if (a == null) return b;
  if (b == null) return a;
  return a < b ? a : b;
}
