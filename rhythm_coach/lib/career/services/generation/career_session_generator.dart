import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../models/anatomy_profile.dart';
import '../../../models/final_category.dart';
import '../../../models/punishment.dart';
import '../../../models/session.dart';
import '../../../models/session_step.dart';
import '../../../services/capability_axis.dart';
import '../../../services/capability_service.dart';
import '../../models/career_generation_inputs.dart';
import '../../models/challenge.dart';
import '../../../models/posture.dart';
import '../../models/level_milestone.dart';
import '../../../models/hold_move.dart';
import '../../../services/beep_engine.dart';
import '../../models/phrase_bank.dart';
import '../../models/posture_unlock.dart';
import '../../models/session_length_choice.dart';
import '../../models/specialization.dart';
import '../../models/unlock_key.dart';
import '../career_difficulty_resolver.dart';
import '../career_level_gates.dart';

// Re-exports : les rules n'importent que ce fichier.
export '../../../models/anatomy_profile.dart' show AnatomyProfile;
export '../../../models/final_category.dart' show FinalCategory;
export '../../../models/session.dart' show SessionMode;
export '../../../models/session_step.dart' show Position, SessionStep;
export '../../../services/capability_axis.dart' show CapabilityAxis;
export '../../models/career_level.dart' show CareerLevel;
export '../../models/phrase_bank.dart' show PhraseBank;
export '../../models/session_length_choice.dart' show SessionLengthChoice;
export '../../models/specialization.dart'
    show SpecializationAllocation, SpecializationBranch;
export '../../models/unlock_key.dart' show UnlockKey;

import 'bpm_pacing.dart';
import 'capability_clamps.dart';
import 'difficulty_dispatch.dart';
import 'final_picker.dart';
import 'finish_phase.dart';
import 'gen_facade.dart';
import 'generation_context.dart';
import 'humiliation_gates.dart';
import 'milestone_scheduler.dart';
import 'mode_rules.dart';
import 'mode_rules_registry.dart';
import 'position_pickers.dart';
import 'punishment_builder.dart';
import 'rhythm_chain_tracker.dart';
import 'rhythmic_pattern_buffer.dart';
import 'session_config.dart';
import 'session_runtime_state.dart';
import 'stamina_model.dart';
import 'step_builders.dart';
import 'step_draft.dart';

export 'bpm_pacing.dart' show BpmPacing;
export 'capability_clamp_surface.dart' show CapabilityClampSurface;
export 'capability_clamps.dart' show CapabilityClamps;
export 'difficulty_dispatch.dart' show DifficultyDispatch;
export 'final_picker.dart' show FinalPicker;
export 'finish_phase.dart' show FinishPhase;
export 'gen_facade.dart' show GenFacade;
export 'generation_context.dart' show GenerationContext;
export 'milestone_scheduler.dart' show MilestoneScheduler;
export 'humiliation_gates.dart' show HumiliationGates;
export 'mode_continuity_state.dart' show ModeContinuityState;
export 'mode_picker.dart' show ModePicker;
export 'position_pickers.dart' show PositionPickers;
export 'punishment_builder.dart' show PunishmentBuilder;
export 'mode_rules.dart'
    show
        BreathRecoveryCtx,
        DifficultyCtx,
        DraftCtx,
        FakeBreathCtx,
        FinalCtx,
        FinalVariant,
        GenFacadeSurface,
        IntroCtx,
        IntroStandardCtx,
        MiniWaveCtx,
        ModeRules,
        ModeSemanticRole,
        PostFinalCtx,
        PostFinalVariant,
        PostWaveBreathCtx,
        PreFinisherCtx,
        RecoveryAvailability,
        RecoveryCtx,
        SwallowCtx,
        clampHeldDuration,
        tryDescendFrom,
        tryDescendToWithGuard;
export 'mode_rules_registry.dart' show defaultModeRulesRegistry;
export 'rhythm_chain_tracker.dart' show RhythmChainTracker;
export 'rhythmic_pattern_buffer.dart' show RhythmicPatternBuffer;
export 'session_config.dart' show SessionConfig;
export 'session_runtime_state.dart' show SessionRuntimeState;
export 'stamina_model.dart' show StaminaModel;
export 'step_builders.dart' show StepBuilders;
export 'step_draft.dart' show StepDraft;
export 'step_type.dart' show StepType;

class CareerGenerationResult {
  final Session session;
  final List<double> staminaProfile;
  final CapabilityAxis? overloadAxis;

  final Challenge? challenge;

  const CareerGenerationResult({
    required this.session,
    required this.staminaProfile,
    this.overloadAxis,
    this.challenge,
  });
}

const int kChallengeBreathDurationSeconds = 13;

const double kChallengeInsertionFraction = 0.60;

class CareerSessionGenerator {
  static const int _finisherBudgetSeconds = 12;

  static List<int> _computeChallengeTriggerTimes({
    required int count,
    required int genUntil,
  }) {
    if (count == 0) return const [];
    if (count == 1) {
      return [(genUntil * kChallengeInsertionFraction).round()];
    }
    const double start = 0.20;
    const double end = 0.80;
    return List<int>.generate(count, (i) {
      final frac = start + (end - start) * i / (count - 1);
      return (genUntil * frac).round();
    });
  }

  static const int _breakMinDurationSeconds = 60;
  static const int _breakMaxDurationSeconds = 120;

  static const int _breakIntervalLowEnduranceSeconds = 7 * 60;
  static const int _breakIntervalHighEnduranceSeconds = 12 * 60;
  static const int _enduranceFullPoints = 5;

  static const int _postureFirstChangeMinSeconds = 4 * 60;
  static const int _postureFirstChangeMaxSeconds = 7 * 60;
  static const int _postureChangeMinIntervalSeconds = 6 * 60;
  static const int _postureChangeMaxIntervalSeconds = 10 * 60;

  static const int _postureMergeWindowSeconds = 2 * 60;

  /// Absorbe l'écart planifié/réel : une pause tombe à la frontière de bloc qui suit son trigger.
  static const int _breakChallengeGapSeconds = 60;

  /// Sans [challengeWindows], le trou d'effort d'une pause peut avaler le trigger d'un défi.
  static int? _breakTriggerTime({
    required int previousEnd,
    required int intervalSeconds,
    required int effortEnd,
    required int pauseSeconds,
    required int genUntil,
    List<(int, int)> challengeWindows = const [],
  }) {
    if (intervalSeconds <= 0) return null;
    final ideal = previousEnd + intervalSeconds;
    if (ideal - pauseSeconds >= effortEnd) return null;
    return _breakSlotClearOf(ideal, genUntil: genUntil, busy: challengeWindows);
  }

  static int _breakSlotClearOf(
    int ideal, {
    required int genUntil,
    required List<(int, int)> busy,
  }) {
    const span = _breakMaxDurationSeconds + _breakChallengeGapSeconds;
    bool collides(int t) => busy
        .any((w) => t < w.$2 + _breakChallengeGapSeconds && t + span > w.$1);
    if (!collides(ideal)) return ideal;
    const lowest = _breakIntervalLowEnduranceSeconds;
    final highest = genUntil - span;
    int? best;
    for (final w in busy) {
      for (final candidate in [w.$2 + _breakChallengeGapSeconds, w.$1 - span]) {
        if (candidate < lowest || candidate > highest) continue;
        if (collides(candidate)) continue;
        if (best == null || (candidate - ideal).abs() < (best - ideal).abs()) {
          best = candidate;
        }
      }
    }
    return best ?? ideal;
  }

  /// Sans marge pour les prolongations : le gel d'horloge du défi les absorbe à l'exécution.
  static int _estimatedChallengeDuration(Challenge ch) =>
      ch.nominalDurationSeconds;

  static const int _preFinisherBudgetSeconds = 30;

  final Random _rng;

  /// À part de [_rng] : ces tirages ne décalent pas le reste de la séance.
  final Random _movesRng;
  PhraseBank? _bank;
  bool _holdMovesAnnounced = false;

  late SessionConfig _config;

  late SessionRuntimeState _state;

  late RhythmChainTracker _rhythmChain;
  final RhythmicPatternBuffer _patternBuffer = RhythmicPatternBuffer();

  late GenFacade _facade;

  late CapabilityClamps _capClamps;

  late FinalPicker _finalPicker;

  late PositionPickers _positionPickers;

  late DifficultyDispatch _dispatch;

  late StepBuilders _stepBuilders;

  late FinishPhase _finishPhase;

  final Map<SessionMode, ModeRules> _rules;

  CareerSessionGenerator({
    int? seed,
    Map<SessionMode, ModeRules>? rules,
  })  : _rng = seed != null ? Random(seed) : Random(),
        _movesRng = seed != null ? Random(seed ^ 0x7e9e) : Random(),
        _rules = rules ?? defaultModeRulesRegistry;

  SessionMode _resolveModeForRole(ModeSemanticRole role) {
    for (final entry in _rules.entries) {
      if (entry.value.roles.contains(role)) return entry.key;
    }
    throw StateError(
      'ModeSemanticRole.$role : aucun mode du registry ne le déclare',
    );
  }

  ({CapabilityAxis? axis, double factor}) _pickOverload({
    required CapabilityProfile? profile,
    required Map<CapabilityAxis, double> ceilings,
    required bool includeHand,
  }) {
    final pick = CapabilityClamps.pickOverloadAxis(
      profile: profile,
      ceilings: ceilings,
      rng: _rng,
      includeHand: includeHand,
    );
    if (kDebugMode && pick.axis != null) {
      final sr = profile?.stateOf(pick.axis!).successRate ?? 0.0;
      debugPrint('[career-gen] overload axis=${pick.axis!.storageKey} '
          'factor=${pick.factor.toStringAsFixed(3)} '
          'sr=${sr.toStringAsFixed(2)}');
    }
    return (axis: pick.axis, factor: pick.factor);
  }

  StepDraft _clampToCapability(StepDraft d) => _capClamps.clampToCapability(d);

  /// À appeler après avoir posé `_config`, que chaque sous-système lit.
  void _initScratchpad({
    required Set<UnlockKey> unlockedKeys,
    required bool clearPatternBuffer,
  }) {
    _state = SessionRuntimeState.fresh(rng: _rng);
    _state.unlockedKeys = unlockedKeys;
    if (clearPatternBuffer) _patternBuffer.clear();
    _capClamps = CapabilityClamps(
      config: _config,
      bpmRange: _config.bpmRange,
      holdRange: _config.holdDurationRange,
      rules: _rules,
    );
    // Après `_capClamps`, dont il lit le facteur de surcharge.
    _rhythmChain = RhythmChainTracker(
      motionStreakComfort:
          _config.capProfile?.comfortOf(CapabilityAxis.rhythmMotionStreak),
      motionStreakOverloadFactor:
          _capClamps.overloadFactorFor(CapabilityAxis.rhythmMotionStreak),
    );
    _finalPicker = FinalPicker(
      config: _config,
      unlockedKeys: _state.unlockedKeys,
      rng: _rng,
      capClamps: _capClamps,
      rules: _rules,
    );
    _positionPickers = PositionPickers(
      config: _config,
      unlockedKeys: _state.unlockedKeys,
      rng: _rng,
      rules: _rules,
    );
    _facade = GenFacade(
      config: _config,
      state: _state,
      rng: _rng,
      rhythmChain: _rhythmChain,
      positionPickers: _positionPickers,
    );
    _dispatch = DifficultyDispatch(
      config: _config,
      state: _state,
      rng: _rng,
      rules: _rules,
      rhythmChain: _rhythmChain,
      facade: _facade,
      positionPickers: _positionPickers,
    );
    _stepBuilders = StepBuilders(
      config: _config,
      state: _state,
      rng: _rng,
      rules: _rules,
      facade: _facade,
      positionPickers: _positionPickers,
      enforceHumiliationRequired: _enforceHumiliationRequired,
      clampToCapability: _clampToCapability,
      isUnlocked: _isUnlocked,
    );
    _finishPhase = FinishPhase(
      config: _config,
      state: _state,
      rng: _rng,
      rules: _rules,
      finalPicker: _finalPicker,
      positionPickers: _positionPickers,
      emitStep: _emitStep,
      pickPhraseForDraft: _pickPhraseForDraft,
      clampToCapability: _clampToCapability,
      enforceHumiliationRequired: _enforceHumiliationRequired,
      trackPushedStep: _trackPushedStep,
      advanceSalivaSim: _advanceSalivaSim,
    );
  }

  CareerGenerationResult generate({
    required int level,
    required PhraseBank bank,
    int? durationSeconds,
    SessionLengthChoice? lengthChoice,
    int? sessionsCompleted,
    bool includeHand = true,
    int encoreChainIndex = 0,
    String? openingPhrase,
    bool quickie = false,
    SpecializationAllocation? specialization,
    bool intense = false,
    bool useMe = false,
    double obedience = 100.0,
    double humiliationCareer = 0.0,
    double humiliationSession = 0.0,
    Set<UnlockKey> unlockedKeys = const {},
    Map<SessionMode, double> coachModeWeights = const {},
    String? sessionName,
    String? sessionNameQuickie,
    AnatomyProfile anatomy = AnatomyProfile.defaults,
    MilestonePlan milestones = MilestonePlan.none,
    bool durationExcludesFinish = false,

    /// Son `overloadAxis` est ignoré : `generate()` tire le sien.
    CapabilityInputs capability = CapabilityInputs.none,
    CustomOverrides custom = CustomOverrides.none,
    ChallengeInputs challenge = ChallengeInputs.none,
    bool scriptedBreaks = false,
    PostureScript carry = PostureScript.none,
  }) {
    _bank = bank;
    _holdMovesAnnounced = false;
    // Pas dans le constructeur de `MilestonePlan` : `.placement` y casserait `const MilestonePlan.none`.
    assert(
      milestones.finalMilestone == null ||
          milestones.finalMilestone!.placement ==
              MilestonePlacement.finalApotheose,
      'finalMilestone doit avoir placement=finalApotheose',
    );
    assert(
      milestones.bodies.every((m) => m.placement == MilestonePlacement.body),
      'milestones.bodies doivent avoir placement=body',
    );
    assert(
      milestones.bodies.length <= 2,
      'milestones.bodies : au plus 2 milestones body par séance pour l\'instant',
    );
    final cfg = (sessionsCompleted != null && lengthChoice != null)
        ? CareerDifficultyResolver.resolveForCareer(
            sessionsCompleted: sessionsCompleted,
            lengthChoice: lengthChoice,
          )
        : CareerDifficultyResolver.resolve(level);
    final overload = _pickOverload(
      profile: capability.profile,
      ceilings: capability.sessionCeilings,
      includeHand: includeHand,
    );
    _config = SessionConfig(
      level: level,
      includeHand: includeHand,
      // « Utilise-moi » : le plancher throat de `PositionPickers` exige un plafond ≥ throat.
      maxDepthIndex: useMe
          ? Position.full.index
          : (custom.maxDepthIndex ??
              CareerLevelGates.maxDepthIndexForProfile(capability.profile)),
      spec: specialization ?? SpecializationAllocation.empty(),
      anatomy: anatomy,
      coachModeWeights: coachModeWeights,
      bpmRange: custom.normalizedBpmRange,
      holdDurationRange: custom.normalizedHoldDurationRange,
      customAnchor: custom.anchor,
      humiliationCareer: humiliationCareer,
      humiliationSession: humiliationSession,
      obedience: obedience,
      capProfile: capability.profile,
      capCeilings: capability.sessionCeilings,
      overloadAxis: overload.axis,
      overloadFactor: overload.factor,
      lengthChoice: lengthChoice,
      intense: intense,
      encoreChainIndex: encoreChainIndex,
      scriptedBreaks: scriptedBreaks,
      useMe: useMe,
    );
    _initScratchpad(unlockedKeys: unlockedKeys, clearPatternBuffer: true);
    _initialPose = _pickInitialPose(unlockedKeys);
    final effectiveDuration = durationSeconds ??
        lengthChoice?.durationSeconds ??
        (quickie ? 6 * 60 : cfg.durationSeconds);
    final intenseBaseFloor =
        (0.65 + 0.05 * max(0, encoreChainIndex)).clamp(0.65, 0.75);
    final intensityFloor = custom.intensityFloor ??
        (quickie ? 0.65 : (intense ? intenseBaseFloor : 0.0));
    final boostsCount = cfg.boostsCount + max(0, encoreChainIndex) * 2;
    final isLowLevel = CareerLevelGates.isLowLevelIntro(
      level: level,
      quickie: quickie,
      intense: intense,
    );
    final finalMilestone = milestones.finalMilestone;
    final useFinalMilestone = finalMilestone != null;
    final finalBudget = useFinalMilestone
        ? finalMilestone.durationSeconds
        : _finisherBudgetSeconds;
    final genUntilBase = durationExcludesFinish
        ? effectiveDuration
        : effectiveDuration -
            finalBudget -
            (isLowLevel && !useFinalMilestone ? _preFinisherBudgetSeconds : 0);

    final steps = <SessionStep>[];
    // Le profil couvre aussi les fenêtres réservées (défis, pauses), sinon il serait tronqué.
    final maxChallengeReserve = challenge.challenges.fold<int>(
      0,
      (sum, ch) =>
          sum +
          kChallengeBreathDurationSeconds +
          _estimatedChallengeDuration(ch),
    );
    final carrying = !carry.isEmpty;
    final maxPauseReserve = carrying
        ? carry.pauseSeconds
        : _config.scriptedBreaks
            ? (genUntilBase ~/ _breakIntervalLowEnduranceSeconds + 1) *
                _breakMaxDurationSeconds
            : 0;
    final profile = List<double>.filled(
        effectiveDuration + maxChallengeReserve + maxPauseReserve + 60,
        StaminaModel.cap);

    final ctx = GenerationContext(
      steps: steps,
      profile: profile,
      encoreChainIndex: encoreChainIndex,
      effectiveDuration: effectiveDuration,
      boostsCount: boostsCount,
      genUntil: genUntilBase,
      intensityFloor: intensityFloor,
      quickie: quickie,
      noStats: custom.noStats,
      cfg: cfg,
      bank: bank,
      sessionName: sessionName,
      sessionNameQuickie: sessionNameQuickie,
      milestoneTextResolver: milestones.textResolver,
      insertedBodies: milestones.bodies,
    );

    final milestoneScheduler = MilestoneScheduler.fromBodies(
      state: _state,
      pushMilestoneSequence: _pushMilestoneSequence,
      bodies: milestones.bodies,
      effectiveDuration: effectiveDuration,
    );

    // Step #0 jamais text-only : le contrôleur en tire `_lastConfigStep`, requis après un fail.
    if (milestoneScheduler.replacesIntro) {
      milestoneScheduler.insertIntroReplacement(ctx);
    } else {
      final firstRaw =
          _stepBuilders.firstStep(quickie: quickie, intense: intense);
      final first = _config.useMe ? firstRaw : _clampToCapability(firstRaw);
      String? attemptPhrase;
      if (_config.overloadAxis != null &&
          openingPhrase == null &&
          !quickie &&
          _rng.nextDouble() <
              CapabilityRegulator.progressPhraseChanceForLevel(level)) {
        final raw = bank.pickProgressPhrase(
            _config.overloadAxis!.storageKey, 'attempt', _rng);
        if (raw != null && raw.isNotEmpty) attemptPhrase = raw;
      }
      final firstText = attemptPhrase ??
          openingPhrase ??
          _pickPhraseForDraft(bank, first, 'soft');
      steps.add(_draftToStep(first, time: 0, text: firstText));
      _state.recordLastAction(first, firstText);
      _state.lastBpm = first.bpm ?? _state.lastBpm;
      _trackPushedStep(first.mode, first.to,
          from: first.from, bpm: first.bpm, duration: first.duration);
      final staminaBefore = ctx.stamina;
      ctx.stamina =
          StaminaModel.apply(ctx.stamina, first, 0.0, cfg, rules: _rules);
      StaminaModel.fillProfile(profile, 0, first.duration ?? 1, ctx.stamina,
          valueStart: staminaBefore);
      _advanceSalivaSim(first);
      ctx.time += first.duration ?? 1;
    }

    final challengeQueue = List<Challenge>.from(challenge.challenges);
    final plannedTriggerTimes = _computeChallengeTriggerTimes(
      count: challengeQueue.length,
      genUntil: ctx.genUntil,
    );
    final challengeTriggerTimes = <int>[];
    // Indexée comme `challengeTriggerTimes` : le contrôleur les apparie par position.
    final insertedChallenges = <Challenge>[];
    var nextChallengeIndex = 0;

    final breakInterval = _config.scriptedBreaks ? _breakIntervalSeconds() : 0;
    final breakBusyWindows = <(int, int)>[
      for (var i = 0; i < plannedTriggerTimes.length; i++)
        (
          plannedTriggerTimes[i],
          plannedTriggerTimes[i] +
              kChallengeBreathDurationSeconds +
              _estimatedChallengeDuration(challengeQueue[i]),
        ),
    ];
    var pauseSecondsPlaced = 0;
    var previousBreakEnd = 0;
    int? breakTriggerTime(int index) {
      if (carrying) {
        return index < carry.breaks.length ? carry.breaks[index].time : null;
      }
      return _breakTriggerTime(
        previousEnd: previousBreakEnd,
        intervalSeconds: breakInterval,
        effortEnd: genUntilBase,
        pauseSeconds: pauseSecondsPlaced,
        genUntil: ctx.genUntil,
        challengeWindows: breakBusyWindows,
      );
    }

    final sessionBreaks = <ScriptedBreak>[];
    final postureChanges = <PostureChange>[];
    var nextBreakIndex = 0;
    var nextBreakAt = breakTriggerTime(0);
    var currentPose =
        postureTaughtByMilestone(milestoneScheduler.lastInserted?.id) ??
            _initialPose;
    var nextCarriedChange = 0;
    int? nextPostureChangeAt = _config.scriptedBreaks && !carrying
        ? _postureFirstChangeMinSeconds +
            _rng.nextInt(_postureFirstChangeMaxSeconds -
                _postureFirstChangeMinSeconds +
                1)
        : null;

    while (ctx.time < ctx.genUntil) {
      if (milestoneScheduler.tryInsertAt(ctx)) {
        final taught =
            postureTaughtByMilestone(milestoneScheduler.lastInserted?.id);
        if (taught != null && _config.scriptedBreaks) {
          currentPose = taught;
          nextPostureChangeAt = ctx.time + _pickPostureChangeInterval();
        }
        if (ctx.time >= ctx.genUntil) break;
        continue;
      }
      if (nextBreakAt != null && ctx.time >= nextBreakAt) {
        final carried = carrying ? carry.breaks[nextBreakIndex] : null;
        final dur = carried?.durationSeconds ?? _pickBreakDuration();
        final nextTrigger =
            carried == null && nextChallengeIndex < challengeQueue.length
                ? plannedTriggerTimes[nextChallengeIndex]
                : null;
        if (nextTrigger != null &&
            nextTrigger > ctx.time &&
            nextTrigger < ctx.time + dur + kChallengeBreathDurationSeconds) {
          nextBreakAt = breakBusyWindows[nextChallengeIndex].$2 +
              _breakChallengeGapSeconds;
          continue;
        }
        if (ctx.genUntil - ctx.time >= dur) {
          ctx.reservedWindowSeconds += dur;
          final end = ctx.time + dur;
          final changeDue = carried == null &&
              nextPostureChangeAt != null &&
              nextPostureChangeAt <= end + _postureMergeWindowSeconds;
          final newPose = carried != null
              ? carried.newPose
              : (changeDue ? _pickNextPose(unlockedKeys, currentPose) : null);
          if (carried != null && newPose != null) currentPose = newPose;
          sessionBreaks.add(ScriptedBreak(
            time: ctx.time,
            durationSeconds: dur,
            newPose: newPose,
            orders: carried?.orders ?? const [],
          ));
          if (changeDue) {
            if (newPose != null) currentPose = newPose;
            nextPostureChangeAt =
                newPose == null ? null : end + _pickPostureChangeInterval();
          }
          ctx.time = end;
          pauseSecondsPlaced += dur;
          previousBreakEnd = nextBreakAt + dur;
          breakBusyWindows
              .add((end - dur, end - dur + _breakMaxDurationSeconds));
          nextBreakAt = breakTriggerTime(++nextBreakIndex);
          continue;
        }
        // Sauté, sinon le test resterait vrai à chaque tour et bloquerait la boucle.
        previousBreakEnd = nextBreakAt;
        nextBreakAt = breakTriggerTime(++nextBreakIndex);
      }
      final postureDue = carrying
          ? (nextCarriedChange < carry.changes.length
              ? carry.changes[nextCarriedChange].time
              : null)
          : nextPostureChangeAt;
      if (postureDue != null &&
          ctx.time >= postureDue &&
          !(nextBreakAt != null &&
              nextBreakAt - ctx.time <= _postureMergeWindowSeconds) &&
          !(nextChallengeIndex < challengeQueue.length &&
              ctx.time >= plannedTriggerTimes[nextChallengeIndex])) {
        final pose = carrying
            ? carry.changes[nextCarriedChange++].pose
            : _pickNextPose(unlockedKeys, currentPose);
        if (pose != null) {
          postureChanges.add(PostureChange(time: ctx.time, pose: pose));
          currentPose = pose;
          if (!carrying) {
            nextPostureChangeAt = ctx.time + _pickPostureChangeInterval();
          }
        } else {
          nextPostureChangeAt = null;
        }
      }
      if (!_config.useMe && _tryEmitMiniWaveCycle(ctx)) continue;
      if (!_config.useMe && _tryEmitSwallowOrder(ctx)) continue;
      // Pas de test de place : l'enveloppe étend `genUntil`, le test mesurerait un budget qu'elle étend.
      if (nextChallengeIndex < challengeQueue.length &&
          ctx.time >= plannedTriggerTimes[nextChallengeIndex]) {
        final nextChallenge = challengeQueue[nextChallengeIndex];
        const breathDur = kChallengeBreathDurationSeconds;
        final reservedStepDur = _estimatedChallengeDuration(nextChallenge);
        challengeTriggerTimes.add(ctx.time);
        insertedChallenges.add(nextChallenge);
        steps.add(SessionStep(
          time: ctx.time,
          mode: SessionMode.breath,
          duration: breathDur,
        ));
        ctx.time += breathDur;
        ctx.time += reservedStepDur;
        ctx.reservedWindowSeconds += breathDur + reservedStepDur;
        nextChallengeIndex++;
        continue;
      }
      _emitMainStepCycle(ctx);
    }
    milestoneScheduler.insertAllRemaining(ctx);

    final silentFinishStartTime = ctx.time;

    if (useFinalMilestone) {
      final finalMilestoneStartTime = ctx.time;
      _pushMilestoneSequence(ctx, milestone: finalMilestone);

      final lastConfigStep = finalMilestone.sequence.lastWhere(
          (s) => !s.isTextOnly,
          orElse: () => finalMilestone.sequence.last);
      final FinalCategory finalCategory;
      if (lastConfigStep.mode != null) {
        final lastDraft = _stepToDraft(lastConfigStep);
        finalCategory = _rules[lastDraft.mode]!.finalCategory(lastDraft);
      } else {
        finalCategory = FinalCategory.medium;
      }

      final finalStepStartTime = finalMilestoneStartTime + lastConfigStep.time;

      steps.add(SessionStep(
        time: ctx.time,
        text: bank.pickCongrats(_rng),
      ));

      return _assembleResult(
        ctx,
        milestoneStartTime: milestoneScheduler.bodyStartTime,
        milestoneDurationSeconds: milestoneScheduler.bodyDurationSeconds,
        secondMilestoneStartTime: milestoneScheduler.secondBodyStartTime,
        secondMilestoneDurationSeconds:
            milestoneScheduler.secondBodyDurationSeconds,
        finalCategory: finalCategory,
        silentFinishStartTime: silentFinishStartTime,
        finalStepStartTime: finalStepStartTime,
        finalMilestoneId: finalMilestone.id,
        finalMilestoneStartTime: finalMilestoneStartTime,
        finalMilestoneDurationSeconds: finalMilestone.durationSeconds,
        challenges: insertedChallenges,
        challengeTriggerTimes: challengeTriggerTimes,
        breaks: sessionBreaks,
        postureChanges: postureChanges,
      );
    }

    final preFinisherTarget = _positionPickers.pickFinisherPosition();

    final preFinisherMode =
        _resolveModeForRole(ModeSemanticRole.preFinisherCore);
    if (isLowLevel && !_config.isModeForbidden(preFinisherMode)) {
      _finishPhase.emitPreFinisher(ctx, preFinisherTarget: preFinisherTarget);
    }

    final burstPick = _finishPhase.pickBurstMode();
    final useHandBurst = burstPick.useHandBurst;
    final burstMode = burstPick.burstMode;

    final lastBoostIndex = _finishPhase.emitBoosts(
      ctx,
      useHandBurst: useHandBurst,
      burstMode: burstMode,
    );

    final finalResult = _finishPhase.emitFinalStep(
      ctx,
      lastBoostIndex: lastBoostIndex,
      burstMode: burstMode,
    );
    final finalCategory = finalResult.finalCategory;
    final finalMode = finalResult.finalMode;
    final finalStepStartTime = finalResult.finalStepStartTime;

    if (!_config.useMe) {
      _finishPhase.emitPostFinal(ctx,
          finalMode: finalMode, holdCeilingIdx: _milestoneHoldCeilingIdx());
    }

    return _assembleResult(
      ctx,
      milestoneStartTime: milestoneScheduler.bodyStartTime,
      milestoneDurationSeconds: milestoneScheduler.bodyDurationSeconds,
      secondMilestoneStartTime: milestoneScheduler.secondBodyStartTime,
      secondMilestoneDurationSeconds:
          milestoneScheduler.secondBodyDurationSeconds,
      finalCategory: finalCategory,
      silentFinishStartTime: silentFinishStartTime,
      finalStepStartTime: finalStepStartTime,
      challenges: insertedChallenges,
      challengeTriggerTimes: challengeTriggerTimes,
      breaks: sessionBreaks,
      postureChanges: postureChanges,
    );
  }

  /// Ordre interne libre : chaque opération mute un store distinct sans lire ceux des autres.
  void _emitStep(
    GenerationContext ctx, {
    required StepDraft draft,
    required String text,
    required double progress,
    required bool asTransit,
    bool updateLastBpm = false,
    bool intense = false,
  }) {
    ctx.steps
        .add(_draftToStep(draft, time: ctx.time, text: text, intense: intense));
    final staminaBefore = ctx.stamina;
    final newStamina = StaminaModel.apply(
      ctx.stamina,
      draft,
      progress,
      ctx.cfg,
      rules: _rules,
    );
    _advanceSalivaSim(draft);
    StaminaModel.fillProfile(
      ctx.profile,
      ctx.time,
      draft.duration!,
      newStamina,
      valueStart: staminaBefore,
    );
    if (asTransit) {
      _state.recordLastTransit(draft.mode, text);
    } else {
      _state.recordLastAction(draft, text);
    }
    if (updateLastBpm) {
      _state.lastBpm = draft.bpm ?? _state.lastBpm;
    }
    _trackPushedStep(
      draft.mode,
      draft.to,
      from: draft.from,
      bpm: draft.bpm,
      duration: draft.duration,
    );
    ctx.time += draft.duration!;
    ctx.stamina = newStamina;
  }

  bool _tryEmitMiniWaveCycle(GenerationContext ctx) {
    if (!_shouldEmitMiniWave(
        ctx.time, ctx.effectiveDuration, ctx.stamina, ctx.genUntil)) {
      return false;
    }
    final progressForWave = ctx.progress;
    final humilCapForWave = _config.humilCapAt(ctx.time);
    final waveDrafts = _stepBuilders.buildMiniWave(humilCapForWave);
    for (final wd in waveDrafts) {
      final waveText = _pickPhraseForDraft(ctx.bank, wd, 'hard');
      _emitStep(
        ctx,
        draft: wd,
        text: waveText,
        progress: progressForWave,
        asTransit: false,
        updateLastBpm: true,
        intense: true,
      );
    }
    final postWaveProgress = ctx.progress;
    final postWaveBreath = _stepBuilders.buildPostWaveBreath(
        ctx.stamina, postWaveProgress, ctx.cfg, ctx.genUntil - ctx.time);
    if (postWaveBreath != null) {
      final breathText = _pickPhrase(
        ctx.bank,
        _resolveModeForRole(ModeSemanticRole.breath),
        'soft',
      );
      _emitStep(
        ctx,
        draft: postWaveBreath,
        text: breathText,
        progress: postWaveProgress,
        asTransit: true,
      );
    }
    _state.nextMiniWaveAt = ctx.time + 240 + _rng.nextInt(61);
    return true;
  }

  bool _tryEmitSwallowOrder(GenerationContext ctx) {
    final swallowDraft =
        _stepBuilders.maybeBuildSwallowOrder(ctx.time, ctx.genUntil);
    if (swallowDraft == null) return false;
    final swallowMode = swallowDraft.mode;
    final swallowText = ctx.bank.pickSwallowOrder(_rng) ??
        _pickPhrase(ctx.bank, swallowMode, 'hard');
    ctx.steps
        .add(_draftToStep(swallowDraft, time: ctx.time, text: swallowText));
    final staminaBefore = ctx.stamina;
    ctx.stamina = StaminaModel.apply(
        ctx.stamina, swallowDraft, ctx.progress, ctx.cfg,
        rules: _rules);
    _state.salivaSim.forceSwallow();
    StaminaModel.fillProfile(
        ctx.profile, ctx.time, swallowDraft.duration!, ctx.stamina,
        valueStart: staminaBefore);
    _state.recordLastTransit(swallowMode, swallowText);
    _trackPushedStep(swallowMode, null, duration: swallowDraft.duration);
    ctx.time += swallowDraft.duration!;
    _state.lastSwallowOrderAt = ctx.time;
    return true;
  }

  void _emitMainStepCycle(GenerationContext ctx) {
    final progress = ctx.progress;
    final windowMin = StaminaModel.lerp(0.05, 0.50, progress);
    var windowMax =
        min(StaminaModel.lerp(0.30, 1.00, progress), ctx.cfg.maxDifficultyCap);
    final flooredMin = max(windowMin, ctx.intensityFloor);
    final boundedMin = min(flooredMin, windowMax - 0.05).clamp(0.0, 1.0);
    windowMax = max(windowMax, boundedMin + 0.05);

    final diff = boundedMin + _rng.nextDouble() * (windowMax - boundedMin);

    final StepDraft initialDraft;
    final inLastMinute = (ctx.effectiveDuration - ctx.effortTime) <= 60;
    final noRecovery = inLastMinute || _config.useMe;
    final obedienceBonus = (_config.obedience / 100.0).clamp(0.0, 1.0) * 25.0;
    final recoveryThreshold =
        noRecovery ? -1 : (ctx.quickie ? 15 : 30) + obedienceBonus;
    final recoveryRandomThreshold =
        noRecovery ? -1 : (ctx.quickie ? 25 : 50) + obedienceBonus;
    if (ctx.stamina < recoveryThreshold ||
        (ctx.stamina < recoveryRandomThreshold && _rng.nextBool())) {
      initialDraft = _stepBuilders.buildRecoveryStep();
    } else {
      initialDraft = _dispatch.mapDifficultyToStep(diff);
    }
    var draft =
        _rules[initialDraft.mode]!.stripAfterSoft(initialDraft, ctx.steps);

    final humilCap = _config.humilCapAt(ctx.time);
    if (!_config.useMe) draft = _enforceHumiliationRequired(draft, humilCap);

    draft = _applyBpmDiversity(draft);
    draft = _diversifyAmplitude(draft);
    if (!_config.useMe) {
      draft = BpmPacing.maybeApplyBpmRamp(draft, progress, _rng, _config.level);
      // En dernier : les diversifications ci-dessus peuvent dépasser le `comfort`.
      draft = _clampToCapability(draft);
    }

    final draftIsBreath =
        _rules[draft.mode]!.roles.contains(ModeSemanticRole.breath);
    if (!_config.useMe && !draftIsBreath && ctx.genUntil - ctx.time > 8) {
      final delta = StaminaModel.delta(draft, progress, ctx.cfg, rules: _rules);
      final projected = ctx.stamina + delta;
      if (projected < 0) {
        final breathDraft =
            _stepBuilders.buildBreathRecovery(-projected, progress, ctx.cfg);
        final breathText = _pickPhrase(
          ctx.bank,
          _resolveModeForRole(ModeSemanticRole.breath),
          'soft',
        );
        _emitStep(
          ctx,
          draft: breathDraft,
          text: breathText,
          progress: progress,
          asTransit: true,
        );
      }
    }

    // Les sous-segments peuvent dépasser le BPM (≤ +10) : chacun est re-borné.
    final emitDrafts = BpmPacing.diversifyLongSegment(draft, _rng)
        .map(_useMeDepthFloored)
        .map((d) => _config.useMe
            ? _useMeEscalate(d, ctx.time, ctx.genUntil)
            : _clampToCapability(d))
        .toList();

    final tier = diff < 0.33
        ? 'soft'
        : diff < 0.66
            ? 'medium'
            : 'hard';

    for (var partIdx = 0; partIdx < emitDrafts.length; partIdx++) {
      final partDraft = emitDrafts[partIdx];
      final partText =
          partIdx == 0 ? _pickPhraseForDraft(ctx.bank, partDraft, tier) : '';
      _emitStep(
        ctx,
        draft: partDraft,
        text: partText,
        progress: progress,
        asTransit: false,
      );
    }

    final fakeBreath = _config.useMe
        ? null
        : _stepBuilders.maybeBuildFakeBreath(
            lastEmitted: emitDrafts.isNotEmpty ? emitDrafts.last : draft,
            currentStamina: ctx.stamina,
            time: ctx.time,
            genUntil: ctx.genUntil,
            bank: ctx.bank,
            pickPhrase: _pickPhrase,
          );
    if (fakeBreath != null) {
      _emitStep(
        ctx,
        draft: fakeBreath.draft,
        text: fakeBreath.text,
        progress: progress,
        asTransit: true,
      );
    }

    final chain = draft.chainNext;
    if (chain != null && chain.duration != null) {
      _emitStep(
        ctx,
        draft: chain,
        text: '',
        progress: progress,
        asTransit: false,
      );
    }

    if (kDebugMode) {
      debugPrint(
        '[career-gen] t=${ctx.time} mode=${draft.mode.name} '
        'bpm=${draft.bpm} from=${draft.from?.name} to=${draft.to?.name} '
        'dur=${draft.duration} diff=${diff.toStringAsFixed(2)} '
        'stamina=${ctx.stamina.toStringAsFixed(1)} '
        'parts=${emitDrafts.length}',
      );
    }
  }

  bool _shouldEmitMiniWave(
      int time, int effectiveDuration, double stamina, int genUntil) {
    if (effectiveDuration < 720) return false;
    if (!CareerLevelGates.isMiniWaveEligible(
      level: _config.level,
      lengthChoice: _config.lengthChoice,
    )) {
      return false;
    }
    if (time < _state.nextMiniWaveAt) return false;
    if (genUntil - time < 90) return false;
    if (stamina < 35) return false;
    final coreMode = _resolveModeForRole(ModeSemanticRole.miniWaveCore);
    if (_config.isModeForbidden(coreMode)) return false;
    return true;
  }

  StepDraft _stepToDraft(SessionStep step) {
    assert(step.mode != null,
        '_stepToDraft: step text-only — filtrer le caller en amont');
    return StepDraft(
      mode: step.mode!,
      bpm: step.bpm,
      from: step.from,
      to: step.to,
      duration: step.duration ?? 0,
    );
  }

  void _pushMilestoneSequence(
    GenerationContext ctx, {
    required LevelMilestone milestone,
  }) {
    final t = ctx.time;
    var s = ctx.stamina;
    for (final mStep in milestone.sequence) {
      final overrideText =
          ctx.milestoneTextResolver?.call(milestone.id, mStep.time);
      ctx.steps.add(SessionStep(
        time: t + mStep.time,
        text: overrideText ?? mStep.text,
        mode: mStep.mode,
        bpm: mStep.bpm,
        from: mStep.from,
        to: mStep.to,
        duration: mStep.duration,
        swallowMode: mStep.swallowMode,
        awaitReady: mStep.awaitReady,
        anchor: mStep.anchor,
        ratio: mStep.ratio,
      ));
      final staminaBefore = s;
      if (mStep.mode != null) {
        final mDraft = _stepToDraft(mStep);
        s = StaminaModel.apply(s, mDraft, ctx.progress, ctx.cfg, rules: _rules);
        _advanceSalivaSim(mDraft);
      }
      StaminaModel.fillProfile(
          ctx.profile, t + mStep.time, mStep.duration ?? 0, s,
          valueStart: staminaBefore);
      if (mStep.mode != null && !mStep.isTextOnly) {
        _trackPushedStep(mStep.mode!, mStep.to,
            from: mStep.from, bpm: mStep.bpm, duration: mStep.duration);
      }
    }
    final lastStep = milestone.sequence.last;
    _state.lastMode = lastStep.mode ?? _state.lastMode;
    _state.lastText = lastStep.text;
    ctx.time = t + milestone.durationSeconds;
    ctx.stamina = s;
  }

  Posture _initialPose = Posture.free;

  Posture _pickInitialPose(Set<UnlockKey> unlockedKeys) {
    if (!_config.scriptedBreaks) return Posture.free;
    final available = availablePostures(unlockedKeys);
    return available[_rng.nextInt(available.length)];
  }

  int _pickBreakDuration() =>
      _breakMinDurationSeconds +
      _rng.nextInt(_breakMaxDurationSeconds - _breakMinDurationSeconds + 1);

  Posture? _pickNextPose(Set<UnlockKey> unlockedKeys, Posture current) {
    final candidates = [
      for (final p in availablePostures(unlockedKeys))
        if (p != Posture.free && p != current) p,
    ];
    if (candidates.isEmpty) return null;
    return candidates[_rng.nextInt(candidates.length)];
  }

  int _pickPostureChangeInterval() =>
      _postureChangeMinIntervalSeconds +
      _rng.nextInt(_postureChangeMaxIntervalSeconds -
          _postureChangeMinIntervalSeconds +
          1);

  int _breakIntervalSeconds() => StaminaModel.lerp(
        _breakIntervalLowEnduranceSeconds.toDouble(),
        _breakIntervalHighEnduranceSeconds.toDouble(),
        _config.pts(SpecializationBranch.endurance) / _enduranceFullPoints,
      ).round();

  CareerGenerationResult _assembleResult(
    GenerationContext ctx, {
    required int? milestoneStartTime,
    required int? milestoneDurationSeconds,
    required int? secondMilestoneStartTime,
    required int? secondMilestoneDurationSeconds,
    required FinalCategory finalCategory,
    required int silentFinishStartTime,
    required int finalStepStartTime,
    String? finalMilestoneId,
    int? finalMilestoneStartTime,
    int? finalMilestoneDurationSeconds,
    List<Challenge> challenges = const [],
    List<int> challengeTriggerTimes = const [],
    List<ScriptedBreak> breaks = const [],
    List<PostureChange> postureChanges = const [],
  }) {
    final finalDuration = ctx.time + 2;
    final trimmedProfile = List<double>.generate(
      finalDuration,
      (i) => i < ctx.profile.length ? ctx.profile[i] : ctx.stamina,
    );
    return CareerGenerationResult(
      session: Session(
        id: 'career:lvl${_config.level}:${ctx.effectiveDuration}s${ctx.quickie ? ":q" : ""}',
        name: ctx.quickie
            ? (ctx.sessionNameQuickie ??
                'Carrière niveau ${_config.level} — bâclée')
            : (ctx.sessionName ?? 'Carrière niveau ${_config.level}'),
        description: 'Session générée — ${ctx.effectiveDuration} s',
        durationSeconds: finalDuration,
        // Inerte en carrière (chaque step porte son mode) : toute clé conviendrait.
        defaultMode: _rules.keys.first,
        steps: _withHoldMoveCues(ctx.steps),
        milestoneId:
            ctx.insertedBodies.isNotEmpty ? ctx.insertedBodies[0].id : null,
        milestoneStartTime: milestoneStartTime,
        milestoneDurationSeconds: milestoneDurationSeconds,
        secondMilestoneId:
            ctx.insertedBodies.length >= 2 ? ctx.insertedBodies[1].id : null,
        secondMilestoneStartTime: secondMilestoneStartTime,
        secondMilestoneDurationSeconds: secondMilestoneDurationSeconds,
        finalMilestoneId: finalMilestoneId,
        finalMilestoneStartTime: finalMilestoneStartTime,
        finalMilestoneDurationSeconds: finalMilestoneDurationSeconds,
        finalCategory: finalCategory,
        silentFinishStartTime: silentFinishStartTime,
        finalStepTime: finalStepStartTime,
        noStats: ctx.noStats,
        challenges: challenges,
        challengeTriggerTimes: challengeTriggerTimes,
        initialPose: _initialPose,
        breaks: breaks,
        postureChanges: postureChanges,
      ),
      staminaProfile: trimmedProfile,
      overloadAxis: _config.overloadAxis,
      challenge: challenges.isEmpty ? null : challenges.first,
    );
  }

  void _trackPushedStep(SessionMode mode, Position? to,
      {Position? from, int? bpm, int? duration}) {
    _rhythmChain.onStepPushed(mode, duration);
    final rule = _rules[mode]!;
    _state.recordContinuity(rule.classify(to));
    _state.recordRecentMode(mode);
    if (rule.isRhythmic) {
      _patternBuffer.record(mode, from: from, to: to, bpm: bpm);
    }
  }

  int _milestoneHoldCeilingIdx() => _positionPickers.milestoneHoldCeilingIdx();

  void _advanceSalivaSim(StepDraft draft) => _state.advanceSalivaSim(draft);

  Punishment generatePunishment({
    required int level,
    required PhraseBank bank,
    required Set<UnlockKey> unlockedKeys,
    required CapabilityInputs capability,
    SpecializationAllocation? specialization,
    double humiliationCareer = 0.0,
    double humiliationSession = 0.0,
    double obedience = 100.0,
    bool includeHand = true,
    Map<SessionMode, double> coachModeWeights = const {},
    AnatomyProfile anatomy = AnatomyProfile.defaults,
  }) {
    _preparePunishmentScratchpad(
      level: level,
      unlockedKeys: unlockedKeys,
      capability: capability,
      specialization: specialization,
      humiliationCareer: humiliationCareer,
      humiliationSession: humiliationSession,
      obedience: obedience,
      includeHand: includeHand,
      coachModeWeights: coachModeWeights,
      anatomy: anatomy,
    );

    return PunishmentBuilder(
      humilCap: _config.humiliationCareer + _config.humiliationSession,
      includeHand: includeHand,
      bank: bank,
      isUnlocked: _isUnlocked,
      clampToCapability: _clampToCapability,
      pickPhraseForDraft: _pickPhraseForDraft,
    ).build();
  }

  /// Garde les punitions de [pool] dont chaque step franchit, sans être
  /// modifié, les portes de [generatePunishment] : mode permis, unlock,
  /// enveloppe de capacité.
  List<Punishment> playablePunishments(
    List<Punishment> pool, {
    required int level,
    required Set<UnlockKey> unlockedKeys,
    required CapabilityInputs capability,
    bool includeHand = true,
    AnatomyProfile anatomy = AnatomyProfile.defaults,
  }) {
    _preparePunishmentScratchpad(
      level: level,
      unlockedKeys: unlockedKeys,
      capability: capability,
      includeHand: includeHand,
      anatomy: anatomy,
    );
    return pool.where((p) => p.steps.every(_isStepPlayable)).toList();
  }

  bool _isStepPlayable(SessionStep step) {
    if (step.isTextOnly) return true;
    final mode = step.mode;
    if (mode == null) return false;
    final draft = StepDraft(
      mode: mode,
      bpm: step.bpm,
      bpmEnd: step.bpmEnd,
      from: step.from,
      to: step.to,
      duration: step.duration,
    );
    if (_config.isModeForbidden(mode) || !_isUnlocked(draft)) return false;
    final clamped = _clampToCapability(draft);
    return clamped.bpm == draft.bpm &&
        clamped.bpmEnd == draft.bpmEnd &&
        clamped.from == draft.from &&
        clamped.to == draft.to &&
        clamped.duration == draft.duration;
  }

  void _preparePunishmentScratchpad({
    required int level,
    required Set<UnlockKey> unlockedKeys,
    required CapabilityInputs capability,
    SpecializationAllocation? specialization,
    double humiliationCareer = 0.0,
    double humiliationSession = 0.0,
    double obedience = 100.0,
    bool includeHand = true,
    Map<SessionMode, double> coachModeWeights = const {},
    AnatomyProfile anatomy = AnatomyProfile.defaults,
  }) {
    _config = SessionConfig(
      level: level,
      includeHand: includeHand,
      maxDepthIndex:
          CareerLevelGates.maxDepthIndexForProfile(capability.profile),
      spec: specialization ?? SpecializationAllocation.empty(),
      anatomy: anatomy,
      coachModeWeights: coachModeWeights,
      bpmRange: null,
      holdDurationRange: null,
      humiliationCareer: humiliationCareer,
      humiliationSession: humiliationSession,
      obedience: obedience,
      capProfile: capability.profile,
      capCeilings: capability.sessionCeilings,
      overloadAxis: capability.overloadAxis,
      overloadFactor: capability.overloadFactor,
    );
    _initScratchpad(unlockedKeys: unlockedKeys, clearPatternBuffer: false);
  }

  StepDraft _applyBpmDiversity(StepDraft d) {
    final bpm = d.bpm;
    if (bpm == null) return d;
    final newBpm = BpmPacing.diversifyBpm(bpm, _state.lastBpm, _rng);
    _state.lastBpm = newBpm;
    if (newBpm == bpm) return d;
    return StepDraft(
      mode: d.mode,
      bpm: newBpm,
      from: d.from,
      to: d.to,
      duration: d.duration,
    );
  }

  StepDraft _diversifyAmplitude(StepDraft d) {
    final ceiling = _rules[d.mode]!.amplitudeDiversifyCeiling(_facade);
    if (ceiling == null) return d;
    final lastFrom = _state.lastFrom;
    final lastTo = _state.lastTo;
    final exactSameAsLast = lastFrom != null &&
        lastTo != null &&
        d.from == lastFrom &&
        d.to == lastTo;
    final flatPattern = _patternBuffer.wouldBeFlat(d);
    if (!exactSameAsLast && !flatPattern) return d;
    final toIdx = d.to?.index;
    if (toIdx == null) return d;
    final ceil = ceiling;
    final fromIdx = d.from?.index ?? 0;
    final canUp = toIdx + 1 <= ceil;
    final canDown = toIdx - 1 > fromIdx;
    final int newToIdx;
    if (canUp && canDown) {
      newToIdx = _rng.nextBool() ? toIdx + 1 : toIdx - 1;
    } else if (canUp) {
      newToIdx = toIdx + 1;
    } else if (canDown) {
      newToIdx = toIdx - 1;
    } else {
      if (fromIdx > 0 && fromIdx + 1 < toIdx) {
        return StepDraft(
          mode: d.mode,
          bpm: d.bpm,
          from: Position.values[fromIdx - 1],
          to: d.to,
          duration: d.duration,
        );
      }
      return d;
    }
    return StepDraft(
      mode: d.mode,
      bpm: d.bpm,
      from: d.from,
      to: Position.values[newToIdx],
      duration: d.duration,
    );
  }

  /// `from` intact : déjà sous l'ancien `to`, il reste sous le nouveau.
  StepDraft _useMeDepthFloored(StepDraft d) {
    if (!_config.useMe || d.mode != SessionMode.rhythm) return d;
    final toIdx = d.to?.index;
    if (toIdx == null || toIdx >= Position.throat.index) return d;
    return StepDraft(
      mode: d.mode,
      bpm: d.bpm,
      bpmEnd: d.bpmEnd,
      from: d.from,
      to: Position.throat,
      duration: d.duration,
      chainNext: d.chainNext,
    );
  }

  /// Re-borne la durée : calculée pour un tempo plus lent, elle donnerait trop de passages de gorge.
  StepDraft _useMeEscalate(StepDraft d, int time, int genUntil) {
    if (d.mode != SessionMode.rhythm) return d;
    final bpm = BpmPacing.useMeEscalatedBpm(time, genUntil);
    var dur = d.duration;
    if (dur != null && d.to != null) {
      dur =
          BpmPacing.capRhythmDurationByPulses(dur, bpm, d.to, config: _config);
    }
    return StepDraft(
      mode: d.mode,
      bpm: bpm,
      bpmEnd: bpm,
      from: d.from,
      to: d.to,
      duration: dur,
      chainNext: d.chainNext,
    );
  }

  /// L'ancre se décide ici, pas dans `StepDraft` : un champ s'y perdrait aux recopies de draft.
  SessionStep _draftToStep(StepDraft draft,
      {required int time, String text = '', bool intense = false}) {
    final isRhythm = draft.mode == SessionMode.rhythm;
    final isHold = draft.mode == SessionMode.hold;
    BeatAnchor anchor = BeatAnchor.none;
    int ratio = 1;
    int? bpm = draft.bpm;
    final customAnchor = _config.customAnchor;
    if (customAnchor != null && (isRhythm || isHold)) {
      final (point, customRatio) = customAnchor;
      if (isRhythm) {
        anchor = point;
        ratio = customRatio;
      } else if (point == BeatAnchor.to &&
          draft.to != null &&
          draft.to!.index > 0) {
        // `BeepEngine` ne balance que sur `to`, et rien n'est plus aigu que `tip`.
        anchor = BeatAnchor.to;
        ratio = customRatio;
        bpm ??= CareerLevelGates.holdFinalAnchorBpm;
      }
    } else if (isRhythm && intense) {
      anchor = CareerLevelGates.rhythmAnchorFor(
          level: _config.level, bpm: draft.bpm);
      ratio = anchor != BeatAnchor.none
          ? CareerLevelGates.rhythmAnchorDefaultRatio
          : 1;
    } else if (isHold &&
        intense &&
        CareerLevelGates.holdFinalAnchorEligible(
            level: _config.level, to: draft.to)) {
      anchor = BeatAnchor.to;
      ratio = CareerLevelGates.holdFinalAnchorRatio;
      bpm = CareerLevelGates.holdFinalAnchorBpm;
    }
    var stepText = text;
    var moves = const <HoldMove>[];
    if (isHold && anchor == BeatAnchor.none) {
      moves = _holdMovesFor(draft);
      if (moves.any((m) => m.kind == HoldMoveKind.excursion) &&
          !_holdMovesAnnounced) {
        final phrase =
            _bank?.pickFor(SessionMode.hold, 'moves', _movesRng) ?? '';
        if (phrase.isNotEmpty) {
          stepText = text.isEmpty ? phrase : '$text $phrase';
          _holdMovesAnnounced = true;
        }
      }
    }
    return SessionStep(
      time: time,
      text: stepText,
      mode: draft.mode,
      bpm: bpm,
      bpmEnd: draft.bpmEnd,
      from: draft.from,
      to: draft.to,
      duration: draft.duration,
      anchor: anchor,
      ratio: ratio,
      moves: moves,
    );
  }

  List<SessionStep> _withHoldMoveCues(List<SessionStep> steps) {
    final out = <SessionStep>[];
    SessionMode? previous;
    for (final step in steps) {
      out.add(step);
      if (step.isTextOnly) continue;
      if (step.mode == SessionMode.hold) {
        final gap = BeepEngine.transitionGap(
            incoming: SessionMode.hold,
            previous: previous,
            incomingTo: step.to);
        for (final m in step.moves) {
          final category = switch (m.kind) {
            HoldMoveKind.micro => 'micro',
            HoldMoveKind.lickBalls => 'lick_balls',
            HoldMoveKind.excursion => null,
          };
          if (category == null) continue;
          final cue =
              _bank?.pickFor(SessionMode.hold, category, _movesRng) ?? '';
          if (cue.isEmpty) continue;
          out.add(SessionStep(
            time:
                step.time + ((gap.inMilliseconds + m.at * 1000) / 1000).floor(),
            text: cue,
          ));
        }
      }
      previous = step.mode;
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }

  List<HoldMove> _lickBallsFor(Position hold, int dur) {
    if (hold != Position.full ||
        !_isUnlocked(const StepDraft(
            mode: SessionMode.lick,
            bpm: 60,
            from: Position.balls,
            to: Position.balls,
            duration: 10))) {
      return const [];
    }
    final maxLen = min(CareerLevelGates.holdLickBallsMax, dur - 3);
    if (maxLen < CareerLevelGates.holdLickBallsMin) return const [];
    final len = CareerLevelGates.holdLickBallsMin +
        _movesRng.nextInt(maxLen - CareerLevelGates.holdLickBallsMin + 1);
    final at = 1.5 + _movesRng.nextDouble() * (dur - len - 2.5);
    return [
      HoldMove(
        kind: HoldMoveKind.lickBalls,
        at: (at * 10).round() / 10,
        duration: len.toDouble(),
      ),
    ];
  }

  List<HoldMove> _holdMovesFor(StepDraft d) {
    final hold = d.to ?? d.from;
    final dur = d.duration;
    if (hold == null ||
        dur == null ||
        dur < CareerLevelGates.holdMovesMinDuration ||
        _config.level < CareerLevelGates.holdMovesFloorLevel) {
      return const [];
    }
    final roll = _movesRng.nextDouble();
    if (roll < CareerLevelGates.holdLickBallsProbability) {
      final lick = _lickBallsFor(hold, dur);
      if (lick.isNotEmpty) return lick;
    }
    if (roll >= CareerLevelGates.holdMovesProbability) {
      if (roll >=
          CareerLevelGates.holdMovesProbability +
              CareerLevelGates.holdMicroProbability) {
        return const [];
      }
      final maxBurst = min(CareerLevelGates.holdMicroMaxBurst, dur - 3);
      if (maxBurst < CareerLevelGates.holdMicroMinBurst) return const [];
      final burst = CareerLevelGates.holdMicroMinBurst +
          _movesRng.nextInt(maxBurst - CareerLevelGates.holdMicroMinBurst + 1);
      final at = 1.5 + _movesRng.nextDouble() * (dur - burst - 2.5);
      return [
        HoldMove(
          kind: HoldMoveKind.micro,
          at: (at * 10).round() / 10,
          duration: burst.toDouble(),
        ),
      ];
    }
    final canGoDown = hold.index < Position.full.index &&
        _clampToCapability(StepDraft(
              mode: SessionMode.rhythm,
              bpm: 60,
              from: hold,
              to: Position.full,
              duration: dur,
            )).to ==
            Position.full;
    final above = Position.values.where((p) => p.index < hold.index).toList();
    final maxCount = 1 +
        (dur - CareerLevelGates.holdMovesMinDuration) ~/
            CareerLevelGates.holdMovesSecondsPerExtra;
    final count = 1 + _movesRng.nextInt(maxCount);
    final slot = (dur - 2.5) / count;
    final out = <HoldMove>[];
    for (var i = 0; i < count; i++) {
      final down = canGoDown &&
          (above.isEmpty ||
              _movesRng.nextDouble() <
                  CareerLevelGates.holdMovesDownProbability);
      if (!down && above.isEmpty) break;
      final to = down ? Position.full : above[_movesRng.nextInt(above.length)];
      final room = slot - excursionLeg(hold, to).inMilliseconds * 2 / 1000;
      if (room <= 0) continue;
      final at = 1.5 + i * slot + _movesRng.nextDouble() * room;
      out.add(HoldMove(
        kind: HoldMoveKind.excursion,
        at: (at * 10).round() / 10,
        to: to,
      ));
    }
    return out;
  }

  bool _isUnlocked(StepDraft d) => HumiliationGates.isUnlocked(
        d,
        anatomy: _config.anatomy,
        unlockedKeys: _state.unlockedKeys,
        rules: _rules,
      );

  StepDraft _enforceHumiliationRequired(StepDraft draft, double available) =>
      HumiliationGates.enforceRequired(
        draft,
        available,
        clampToCapability: _clampToCapability,
        anatomy: _config.anatomy,
        unlockedKeys: _state.unlockedKeys,
        saliva: _state.salivaSim.value,
        rules: _rules,
      );

  String _pickPhrase(
    PhraseBank bank,
    SessionMode mode,
    String tier, {
    PhraseContext? context,
  }) {
    final effectiveTier = _bumpTierByObedience(tier);
    for (var i = 0; i < 4; i++) {
      final phrase = bank.pickFor(mode, effectiveTier, _rng, context: context);
      if (phrase.isEmpty || phrase != _state.lastText) return phrase;
    }
    return bank.pickFor(mode, effectiveTier, _rng, context: context);
  }

  String _pickPhraseForDraft(
    PhraseBank bank,
    StepDraft draft,
    String tier,
  ) {
    return _pickPhrase(
      bank,
      draft.mode,
      _rules[draft.mode]!.phraseTierFor(draft) ?? tier,
      context: PhraseContext(
        mode: draft.mode,
        depth: draft.to ?? draft.from,
        bpm: draft.bpm,
      ),
    );
  }

  String _bumpTierByObedience(String tier) {
    if (tier == 'boost' || tier == 'finale') return tier;
    final obed = _config.obedience;
    final intense = _config.intense;
    final roll = _rng.nextDouble();
    if (tier == 'soft') {
      double pSoftToMedium;
      if (intense) {
        pSoftToMedium = 1.0;
      } else if (obed >= 150) {
        pSoftToMedium = 0.90;
      } else if (obed >= 80) {
        pSoftToMedium = 0.70;
      } else if (obed >= 30) {
        pSoftToMedium = 0.30;
      } else {
        return tier;
      }
      return roll < pSoftToMedium ? 'medium' : tier;
    }
    if (tier == 'medium') {
      double pMediumToHard;
      if (intense) {
        pMediumToHard = 0.60;
      } else if (obed >= 150) {
        pMediumToHard = 0.60;
      } else if (obed >= 80) {
        pMediumToHard = 0.30;
      } else {
        return tier;
      }
      return roll < pMediumToHard ? 'hard' : tier;
    }
    return tier;
  }
}
