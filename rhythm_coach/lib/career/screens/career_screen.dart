import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../controllers/session_controller.dart';
import '../../controllers/session_regen_args.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/format_helpers.dart';
import '../../models/posture.dart';
import '../../models/session.dart';
import '../../screens/session_screen.dart';
import '../../services/ambience_engine.dart';
import '../../services/beep_engine.dart';
import '../../services/camera_motion_service.dart';
import '../../services/capability_service.dart';
import '../../services/coach_phrases_loader.dart';
import '../../services/punishment_loader.dart';
import '../../services/random_comments_loader.dart';
import '../../services/session_trace.dart';
import '../../services/stats_service.dart';
import '../../services/tts_service.dart';
import '../../services/user_profile_service.dart';
import '../../theme/app_theme.dart';
import '../../l10n/enum_labels.dart';
import '../../main.dart' show coachService, milestoneService;
import '../services/coach_service.dart' show CoachSelectionStatus;
import '../models/career_generation_inputs.dart';
import '../models/challenge.dart';
import '../models/coach.dart';
import '../models/level_milestone.dart';
import '../services/career_difficulty_resolver.dart';
import '../services/career_encore_gate.dart';
import '../services/career_progress_service.dart';
import '../services/challenge_service.dart';
import '../services/debug_settings_service.dart';
import '../services/generation/career_session_generator.dart';
import '../services/phrase_bank_loader.dart';
import '../services/specialization_service.dart';
import '../widgets/coach_portrait.dart';
import '../widgets/free_spec_points_banner.dart';
import '../widgets/free_training_banner.dart';
import '../widgets/limited_time_coach_banner.dart';
import 'coach_picker_screen.dart';
import 'specialization_screen.dart';

class CareerScreen extends StatefulWidget {
  final TtsService tts;
  final BeepEngine beep;
  final AmbienceEngine ambience;
  final UserProfileService userProfile;

  const CareerScreen({
    super.key,
    required this.tts,
    required this.beep,
    required this.ambience,
    required this.userProfile,
  });

  @override
  State<CareerScreen> createState() => _CareerScreenState();
}

class _CareerScreenState extends State<CareerScreen> {
  // Pas `final` : réassigné à chaque retour de séance, et `late final` lèverait LateInitializationError.
  late Future<_CareerBundle> _bundleFuture;
  final CareerProgressService _progress = CareerProgressService();
  final StatsService _stats = StatsService();
  final SpecializationService _specService = SpecializationService();
  final ChallengeService _challengeService = ChallengeService();

  SessionLengthChoice? _selectedLengthChoice;
  bool? _includeHandOverride;
  bool _challengesEnabled = false;
  bool _challengeTutorialSeen = false;

  @override
  void initState() {
    super.initState();
    _bundleFuture = _loadBundle();
    _challengeService.isEnabled().then((v) {
      if (mounted) setState(() => _challengesEnabled = v);
    });
    _challengeService.tutorialSeen().then((v) {
      if (mounted) setState(() => _challengeTutorialSeen = v);
    });
  }

  Future<_CareerBundle> _loadBundle() async {
    final results = await Future.wait([
      PhraseBankLoader().load(),
      PunishmentLoader().load(),
      RandomCommentsLoader().load(),
      _progress.getCompletedSessions(),
      _progress.getIncludeHand(),
      _specService.load(),
      _stats.getHumiliationLevel(),
      _stats.getObedienceLevel(),
      CapabilityService().snapshotProfile(),
      _challengeService.isEnabled(),
      _challengeService.tutorialSeen(),
      _progress.getLastLengthChoice(),
      _stats.getTotalSeconds(),
      DebugSettingsService().getScriptedBreaks(),
    ]);
    final capabilityProfile = results[8] as CapabilityProfile;
    final totalSeconds = results[12] as int;
    final completedSessions = results[3] as int;
    final synthLevel =
        CareerDifficultyResolver.synthLevelFor(completedSessions);
    // Avant `reconcileFromCapability`, qui a besoin des parents consolidés.
    await milestoneService.consolidatePrerequisites();
    await Future.wait([
      milestoneService.reconcileFromCapability(capabilityProfile,
          playerLevel: synthLevel),
      coachService.syncFromTotalSeconds(totalSeconds),
    ]);
    return _CareerBundle(
      bank: results[0] as PhraseBank,
      punishments: results[1] as PunishmentBundle,
      comments: results[2] as RandomCommentsBundle,
      completedSessions: completedSessions,
      includeHand: results[4] as bool,
      specialization: results[5] as SpecializationAllocation,
      humiliationScore: results[6] as double,
      obedienceScore: results[7] as double,
      capabilityProfile: capabilityProfile,
      challengesEnabled: results[9] as bool,
      challengeTutorialSeen: results[10] as bool,
      lastLengthChoice: results[11] as SessionLengthChoice,
      totalSeconds: totalSeconds,
      synthLevel: CareerDifficultyResolver.synthLevelFor(completedSessions),
      scriptedBreaks: results[13] as bool,
    );
  }

  Coach _resolveCoach(_CareerBundle bundle) {
    final selected = coachService.selectedCoach;
    if (selected != null) return selected;
    final principal = coachService.currentTierPrincipal;
    if (principal != null) return principal;
    return coachService.coaches.first;
  }

  Future<void> _openCoachPicker(_CareerBundle bundle) async {
    final picked = await Navigator.of(context).push<Coach?>(
      MaterialPageRoute(
        builder: (_) => CoachPickerScreen(
          service: coachService,
          playerTotalSeconds: bundle.totalSeconds,
          handsEnabled: _includeHandOverride ?? bundle.includeHand,
          tts: widget.tts,
          userProfile: widget.userProfile,
        ),
      ),
    );
    if (picked != null && mounted) setState(() {});
  }

  Future<void> _start(_CareerBundle bundle) async {
    final t = AppLocalizations.of(context);
    final clamped = bundle.synthLevel;
    // Même fallback que `build` : sinon un palier verrouillé mais persisté serait lancé.
    final persistedChoice = _selectedLengthChoice ?? bundle.lastLengthChoice;
    final lengthChoice = resolveSessionLengthChoice(
      persisted: persistedChoice,
      bacheeUnlocked: isSessionLengthBacheeUnlocked(bundle.totalSeconds),
      moyenneUnlocked: isSessionLengthMoyenneUnlocked(
        totalSeconds: bundle.totalSeconds,
        completedSessions: bundle.completedSessions,
      ),
      longueUnlocked: isSessionLengthLongueUnlocked(bundle.totalSeconds),
      aleatoireUnlocked: isSessionLengthAleatoireUnlocked(bundle.totalSeconds),
    );
    // Persister le fallback écraserait pour de bon le choix stocké.
    if (_selectedLengthChoice != null) {
      await _progress.setLastLengthChoice(lengthChoice);
    }
    final isAleatoire = lengthChoice == SessionLengthChoice.aleatoire;
    final effectiveLengthChoice =
        lengthChoice.resolveAleatoireIfNeeded(Random());

    final baseIncludeHand = _includeHandOverride ?? bundle.includeHand;

    final activeCoach = _resolveCoach(bundle);
    if (activeCoach.tier >= 2 &&
        (widget.userProfile.prenom == null ||
            widget.userProfile.prenom!.trim().isEmpty)) {
      final ok = await _promptForPrenom(activeCoach);
      if (!ok || !mounted) return;
    }
    final coachAdvances = coachService.advancesTier(activeCoach);
    final coachBank = activeCoach.toPhraseBank(
        fallback: bundle.bank, specialization: bundle.specialization);
    _installCoachNameResolver(activeCoach);
    await _applyCoachVoicePreset(activeCoach);

    final isBachee = effectiveLengthChoice == SessionLengthChoice.bachee;
    final quickie = isBachee;
    final humiliationScore = await _stats.getHumiliationLevel();
    final obedienceScore = await _stats.getObedienceLevel();
    final bodyCount = effectiveLengthChoice.maxBodyMilestones;
    final anatomy = widget.userProfile.anatomy;
    final showcaseBranch = isBachee ? null : await _specService.peekShowcase();
    final insertedBodies = bodyCount == 0
        ? const <LevelMilestone>[]
        : milestoneService.pendingForList(
            count: bodyCount,
            humiliationScore: humiliationScore,
            obedience: obedienceScore,
            playerLevel: bundle.synthLevel,
            allocation: bundle.specialization,
            capabilityProfile: bundle.capabilityProfile,
            anatomy: anatomy,
            showcaseBranch: showcaseBranch,
          );
    final finalCandidates = isBachee
        ? const <LevelMilestone>[]
        : milestoneService.allPendingFor(
            humiliationScore: humiliationScore,
            obedience: obedienceScore,
            playerLevel: bundle.synthLevel,
            allocation: bundle.specialization,
            capabilityProfile: bundle.capabilityProfile,
            anatomy: anatomy,
            placement: MilestonePlacement.finalApotheose,
          );
    final finalMilestone =
        finalCandidates.isEmpty ? null : finalCandidates.first;
    if (!isBachee) {
      final bodyAll = milestoneService.allPendingFor(
        humiliationScore: humiliationScore,
        obedience: obedienceScore,
        playerLevel: bundle.synthLevel,
        allocation: bundle.specialization,
        capabilityProfile: bundle.capabilityProfile,
        anatomy: anatomy,
      );
      final insertedIds = insertedBodies.map((m) => m.id).toSet();
      final notChosen = <LevelMilestone>[
        ...bodyAll.where((m) => !insertedIds.contains(m.id)),
        if (finalCandidates.length > 1) ...finalCandidates.skip(1),
      ];
      if (notChosen.isNotEmpty) {
        await milestoneService.incrementCandidacyAge(notChosen);
      }
    }
    if (showcaseBranch != null &&
        insertedBodies.any((m) => m.branches.contains(showcaseBranch))) {
      await _specService.consumeShowcase(showcaseBranch);
    }
    final includeHand = (insertedBodies.any((m) => m.requiresHands) ||
            (finalMilestone?.requiresHands ?? false))
        ? true
        : baseIncludeHand;
    await _progress.setIncludeHand(includeHand);
    // Acquis seulement : avec ceux de la milestone insérée, le générateur les jouerait avant elle.
    final unlockedKeys = milestoneService.acquiredUnlockKeys();
    final canEncore = _canEncore(
      level: clamped,
      humiliationScore: humiliationScore,
      obedienceScore: obedienceScore,
    );
    final challenges = <Challenge>[];
    if (_challengesEnabled) {
      final targetCount =
          effectiveLengthChoice.targetChallengesFor(insertedBodies.length);
      final excludedAxes = <CapabilityAxis>{};
      final lastSessionAxes = await _challengeService.lastSessionAxes();
      var isFirst = true;
      for (var i = 0; i < targetCount; i++) {
        final isTuto = isFirst && !_challengeTutorialSeen;
        final strictExcluded = isTuto
            ? excludedAxes
            : <CapabilityAxis>{...excludedAxes, ...lastSessionAxes};
        var next = await _challengeService.buildForSession(
          profile: bundle.capabilityProfile,
          ceilings: const {},
          excludeAxes: strictExcluded,
          rng: Random(),
          isTutorial: isTuto,
          maxChallengeDurationSeconds:
              effectiveLengthChoice.maxChallengeDurationSeconds,
          showcaseBranch: isFirst ? showcaseBranch : null,
          unlocks: unlockedKeys,
          includeHand: includeHand,
        );
        if (next == null && !isTuto && lastSessionAxes.isNotEmpty) {
          next = await _challengeService.buildForSession(
            profile: bundle.capabilityProfile,
            ceilings: const {},
            excludeAxes: excludedAxes,
            rng: Random(),
            isTutorial: false,
            maxChallengeDurationSeconds:
                effectiveLengthChoice.maxChallengeDurationSeconds,
            showcaseBranch: isFirst ? showcaseBranch : null,
            unlocks: unlockedKeys,
            includeHand: includeHand,
          );
        }
        if (next == null) break;
        challenges.add(next);
        excludedAxes.add(next.axis);
        excludedAxes
            .addAll(ChallengeService.axesSharingVisualSignature(next.axis));
        isFirst = false;
      }
      unawaited(_challengeService
          .recordSessionChallenges(challenges.map((c) => c.axis)));
    }
    final result = CareerSessionGenerator().generate(
      level: clamped,
      bank: coachBank,
      lengthChoice: effectiveLengthChoice,
      sessionsCompleted: bundle.completedSessions,
      includeHand: includeHand,
      quickie: quickie,
      specialization: activeCoach.effectiveAllocation(bundle.specialization),
      humiliationCareer: humiliationScore,
      humiliationSession: 0.0,
      obedience: obedienceScore,
      unlockedKeys: unlockedKeys,
      coachModeWeights: activeCoach.modeWeights,
      sessionName: t.careerSessionName(clamped),
      sessionNameQuickie: t.careerSessionNameQuickie(clamped),
      anatomy: widget.userProfile.anatomy,
      milestones: MilestonePlan(
        bodies: insertedBodies,
        finalMilestone: finalMilestone,
        textResolver: milestoneService.getStepText,
      ),
      capability: CapabilityInputs(profile: bundle.capabilityProfile),
      challenge: ChallengeInputs(challenges: challenges),
      scriptedBreaks: bundle.scriptedBreaks,
    );

    var introText = coachBank.pickIntro(Random());
    final initialPose = result.session.initialPose;
    if (initialPose != Posture.free) {
      final postureLine = coachBank.pickPostureChange(initialPose, Random());
      if (postureLine != null && postureLine.isNotEmpty) {
        introText = (introText == null || introText.isEmpty)
            ? postureLine
            : '$introText $postureLine';
      }
    }

    milestoneService.setSessionUnlocks(<UnlockKey>{
      for (final m in insertedBodies) ...m.unlocks,
      ...?finalMilestone?.unlocks,
    });

    final camService = CameraMotionService();
    final verifier = await camService.buildVerifierIfEnabled(widget.tts);

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SessionScreen(
          session: result.session,
          tts: widget.tts,
          beep: widget.beep,
          ambience: widget.ambience,
          punishmentBundle: bundle.punishments,
          randomComments: activeCoach.composeRandomComments(bundle.comments),
          isCareer: true,
          isQuickie: quickie,
          careerLevel: clamped,
          traceOrigin: const SessionTraceOrigin(SessionTraceKind.career),
          staminaProfile: result.staminaProfile,
          capabilityOverloadAxis: result.overloadAxis,
          capabilityProfile: bundle.capabilityProfile,
          unlockedKeys: unlockedKeys,
          includeHand: includeHand,
          introText: introText,
          phraseBank: coachBank,
          holdVerifier: verifier,
          canSave: true,
          coachAdvancesTier: coachAdvances,
          specialization: bundle.specialization,
          specializationService: _specService,
          miniPunishmentRate: activeCoach.miniPunishmentRate,
          coachTag: activeCoach.slug,
          onRequestUpgrade: (ctrl) => _handleUpgrade(ctrl, bundle, clamped),
          onRequestEncore: !canEncore
              ? null
              : (ctrl) => _handleEncore(
                    context: context,
                    bundle: bundle,
                    previousController: ctrl,
                    level: clamped,
                    encoreChainIndex: 1,
                    includeHand: includeHand,
                    quickie: quickie,
                    hideTimer: isAleatoire,
                  ),
          onMilestoneRetry: (ctrl) => _handleMilestoneRetry(
            ctrl,
            bundle,
            clamped,
          ),
          onUseMeEnded: (ctrl) => _handleUseMeEnded(ctrl, bundle, clamped),
          onPostChallengeRegen: (ctrl) => _handlePostChallengeRegen(
            ctrl,
            bundle,
            clamped,
            includeHand,
          ),
          onChallengeOutcome: (ch, _) {
            unawaited(_challengeService.incrementAttempts(ch.axis));
          },
          anatomy: anatomy,
          hideTimerOverride: isAleatoire,
        ),
      ),
    );

    if (verifier != null) camService.stopSessionDetection();
    await _restoreTtsIfBackHere();
    milestoneService.setSessionUnlocks(const {});

    if (challenges.isNotEmpty && challenges.first.isTutorial) {
      await _challengeService.markTutorialSeen();
      if (mounted) setState(() => _challengeTutorialSeen = true);
    }

    setState(() {
      _bundleFuture = _loadBundle();
      _selectedLengthChoice = null;
    });
  }

  void _installCoachNameResolver(Coach coach) {
    if (coach.phrases.nicknames.isEmpty &&
        coach.phrases.coachNicknames.isEmpty) {
      widget.tts.setNameResolver(null);
      return;
    }
    final resolver = coach.buildTextResolver(
      userPrenom: widget.userProfile.prenom,
      userNicknames: widget.userProfile.activePool,
      userFallback: widget.userProfile.activePool,
    );
    widget.tts.setNameResolver(resolver);
  }

  Future<bool> _promptForPrenom(Coach coach) async {
    final controller = TextEditingController();
    final t = AppLocalizations.of(context);
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: AppTheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(t.coachPrenomGateTitle(coach.name)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.coachPrenomGateBody(coach.name),
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: t.coachPrenomGateField,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) {
                  if (controller.text.trim().isNotEmpty) {
                    Navigator.of(ctx).pop(true);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(t.commonCancel),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isEmpty) return;
                Navigator.of(ctx).pop(true);
              },
              child: Text(t.coachPrenomGateConfirm),
            ),
          ],
        );
      },
    );
    if (result == true) {
      await widget.userProfile.setPrenom(controller.text.trim());
      return true;
    }
    return false;
  }

  /// Sous `takeVoiceLead` : une écriture de voix du sélecteur de coach peut être encore en vol.
  Future<void> _applyCoachVoicePreset(Coach coach) {
    final preset = coach.voicePreset;
    if (preset.isEmpty) {
      // Un coach précédent a pu laisser son preset en place.
      return widget.tts.takeVoiceLead(widget.tts.restoreDefaultVoicePreset);
    }
    return widget.tts.takeVoiceLead(
      () => widget.tts.applyCoachVoicePreset(
        coachId: coach.id,
        voiceName: preset.voiceName,
        voiceLocale: preset.voiceLocale,
        rate: preset.rate,
        pitch: preset.pitch,
        skipPreferredVoices: preset.skipPreferredVoices,
      ),
    );
  }

  bool _canEncore({
    required int level,
    required double humiliationScore,
    required double obedienceScore,
  }) {
    return CareerEncoreGate.canEncore(
      level: level,
      humiliationScore: humiliationScore,
      obedienceScore: obedienceScore,
      milestoneService: milestoneService,
    );
  }

  Future<void> _handleUpgrade(
    SessionController ctrl,
    _CareerBundle bundle,
    int currentLevel,
  ) async {
    final t = AppLocalizations.of(context);
    final begPhrase = t.careerUseMeBegPhrase;
    final begWordCount =
        begPhrase.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final begDuration = (begWordCount * 0.6).ceil() + 1;
    final genDuration = ctrl.upgradeRegenDuration(begDuration);
    if (genDuration < 30) return;

    final newLevel = currentLevel;
    final activeCoach = _resolveCoach(bundle);
    final coachBank = activeCoach.toPhraseBank(
        fallback: bundle.bank, specialization: bundle.specialization);

    final humiliationCareer = await _stats.getHumiliationLevel();
    // Valeurs live : les persistées ignorent la séance en cours.
    final obedienceScore = ctrl.obedience.score;
    final humiliationSession = ctrl.humiliation.sessionScore;
    final newGen = CareerSessionGenerator().generate(
      durationSeconds: genDuration,
      durationExcludesFinish: true,
      level: newLevel,
      bank: coachBank,
      includeHand: bundle.includeHand,
      specialization: activeCoach.effectiveAllocation(bundle.specialization),
      intense: true,
      useMe: true,
      humiliationCareer: humiliationCareer,
      humiliationSession: humiliationSession,
      obedience: obedienceScore,
      unlockedKeys: milestoneService.acquiredUnlockKeys(),
      coachModeWeights: activeCoach.modeWeights,
      sessionName: t.careerSessionName(newLevel),
      sessionNameQuickie: t.careerSessionNameQuickie(newLevel),
      anatomy: widget.userProfile.anatomy,
      capability: CapabilityInputs(
        profile: bundle.capabilityProfile,
        sessionCeilings: ctrl.capabilitySessionCeilings,
      ),
    );

    final beg = SessionStep(
      time: 0,
      text: begPhrase,
      mode: SessionMode.beg,
      from: Position.full,
      duration: begDuration,
    );

    await ctrl.requestUpgrade(
      insistentBeg: beg,
      upcomingSession: newGen.session,
      useMe: true,
    );
  }

  Future<Session?> _handleUseMeEnded(
    SessionController ctrl,
    _CareerBundle bundle,
    int level,
  ) async {
    final t = AppLocalizations.of(context);
    final remaining = ctrl.session.durationSeconds - ctrl.elapsedSeconds;
    if (remaining < 30) return null;
    final activeCoach = _resolveCoach(bundle);
    final coachBank = activeCoach.toPhraseBank(
        fallback: bundle.bank, specialization: bundle.specialization);
    final humiliationCareer = await _stats.getHumiliationLevel();
    return CareerSessionGenerator()
        .generate(
          durationSeconds: remaining,
          level: level,
          bank: coachBank,
          includeHand: bundle.includeHand,
          specialization:
              activeCoach.effectiveAllocation(bundle.specialization),
          humiliationCareer: humiliationCareer,
          humiliationSession: ctrl.humiliation.sessionScore,
          obedience: ctrl.obedience.score,
          unlockedKeys: milestoneService.acquiredUnlockKeys(),
          coachModeWeights: activeCoach.modeWeights,
          sessionName: t.careerSessionName(level),
          sessionNameQuickie: t.careerSessionNameQuickie(level),
          anatomy: widget.userProfile.anatomy,
          capability: CapabilityInputs(
            profile: bundle.capabilityProfile,
            sessionCeilings: ctrl.capabilitySessionCeilings,
          ),
        )
        .session;
  }

  Future<bool> _handleMilestoneRetry(
    SessionController ctrl,
    _CareerBundle bundle,
    int level,
  ) async {
    final t = AppLocalizations.of(context);
    final milestoneId = ctrl.currentMilestoneIdInWindow;
    if (milestoneId == null) return false;
    final milestone = milestoneService.findById(milestoneId);
    if (milestone == null) return false;
    if (milestone.placement != MilestonePlacement.body) return false;
    final used = milestoneService.getRetryCount(milestoneId);
    if (used >= milestone.maxRetry) return false;
    await milestoneService.incrementRetryCount(milestoneId);

    const begDuration = 6;
    final regen = ctrl.milestoneRetryRegenArgs(
      begDuration: begDuration,
      milestoneSeconds: milestone.durationSeconds,
    );

    final activeCoach = _resolveCoach(bundle);
    final coachBank = activeCoach.toPhraseBank(
        fallback: bundle.bank, specialization: bundle.specialization);
    final humiliationCareer = await _stats.getHumiliationLevel();
    final obedienceScore = ctrl.obedience.score;
    final humiliationSession = ctrl.humiliation.sessionScore;

    final newGen = CareerSessionGenerator().generate(
      durationSeconds: regen.durationSeconds,
      durationExcludesFinish: true,
      carry: regen.carry,
      level: level,
      bank: coachBank,
      includeHand: bundle.includeHand,
      specialization: activeCoach.effectiveAllocation(bundle.specialization),
      humiliationCareer: humiliationCareer,
      humiliationSession: humiliationSession,
      obedience: obedienceScore,
      unlockedKeys: milestoneService.acquiredUnlockKeys(),
      coachModeWeights: activeCoach.modeWeights,
      sessionName: t.careerSessionName(level),
      sessionNameQuickie: t.careerSessionNameQuickie(level),
      anatomy: widget.userProfile.anatomy,
      milestones: MilestonePlan(
        bodies: [milestone],
        textResolver: milestoneService.getStepText,
      ),
      capability: CapabilityInputs(
        profile: bundle.capabilityProfile,
        sessionCeilings: ctrl.capabilitySessionCeilings,
      ),
    );

    final rng = Random();
    final retryText = coachBank.pickFor(
      SessionMode.beg,
      'soft',
      rng,
    );
    final beg = SessionStep(
      time: 0,
      text: retryText,
      mode: SessionMode.beg,
      duration: begDuration,
    );

    await ctrl.requestUpgrade(
      insistentBeg: beg,
      upcomingSession: newGen.session,
    );
    return true;
  }

  Future<void> _handlePostChallengeRegen(
    SessionController ctrl,
    _CareerBundle bundle,
    int level,
    bool includeHand,
  ) async {
    final t = AppLocalizations.of(context);
    final regen = ctrl.postChallengeRegenArgs();
    if (regen.durationSeconds < 30) return;

    final activeCoach = _resolveCoach(bundle);
    final coachBank = activeCoach.toPhraseBank(
        fallback: bundle.bank, specialization: bundle.specialization);
    final humiliationCareer = await _stats.getHumiliationLevel();
    final humiliationSession = ctrl.humiliation.sessionScore;
    final obedienceScore = ctrl.obedience.score;
    final newUnlocks = milestoneService.acquiredUnlockKeys();

    final newGen = CareerSessionGenerator().generate(
      durationSeconds: regen.durationSeconds,
      durationExcludesFinish: true,
      carry: regen.carry,
      level: level,
      bank: coachBank,
      includeHand: includeHand,
      specialization: activeCoach.effectiveAllocation(bundle.specialization),
      humiliationCareer: humiliationCareer,
      humiliationSession: humiliationSession,
      obedience: obedienceScore,
      unlockedKeys: newUnlocks,
      coachModeWeights: activeCoach.modeWeights,
      sessionName: t.careerSessionName(level),
      sessionNameQuickie: t.careerSessionNameQuickie(level),
      anatomy: widget.userProfile.anatomy,
      capability: CapabilityInputs(
        profile: bundle.capabilityProfile,
        sessionCeilings: ctrl.capabilitySessionCeilings,
      ),
      milestones: ctrl.postChallengeMilestonePlan,
    );

    await ctrl.requestPostChallengeRegen(upcomingSession: newGen.session);
  }

  Future<void> _restoreTtsIfBackHere() async {
    if (mounted && !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    widget.tts.setNameResolver(null);
    await widget.tts.takeVoiceLead(widget.tts.restoreDefaultVoicePreset);
  }

  Future<void> _handleEncore({
    required BuildContext context,
    required _CareerBundle bundle,
    required SessionController previousController,
    required int level,
    required int encoreChainIndex,
    required bool includeHand,
    required bool quickie,
    required bool hideTimer,
  }) async {
    final t = AppLocalizations.of(context);
    // Lu avant que `previousController` soit détaché puis disposé.
    final previousSessionHumiliation =
        previousController.humiliation.sessionScore;
    final previousSessionCeilings =
        previousController.capabilitySessionCeilings;

    // Avant `pushReplacement` : son `dispose()` couperait l'audio de la nouvelle séance.
    await previousController.detachAudio();

    await _stats.recordEncoreAsked();

    final activeCoach = _resolveCoach(bundle);
    final coachAdvances = coachService.advancesTier(activeCoach);
    final coachBank = activeCoach.toPhraseBank(
        fallback: bundle.bank, specialization: bundle.specialization);
    _installCoachNameResolver(activeCoach);
    await _applyCoachVoicePreset(activeCoach);

    final encoreOpening = coachBank.pickEncore(Random()) ??
        CoachPhrasesService.instance.current.encoreFallback;

    final humiliationCareer = await _stats.getHumiliationLevel();
    final obedienceScore = await _stats.getObedienceLevel();
    final canChainEncore = _canEncore(
      level: level,
      humiliationScore: humiliationCareer,
      obedienceScore: obedienceScore,
    );
    final encoreUnlockedKeys = milestoneService.acquiredUnlockKeys();
    final result = CareerSessionGenerator().generate(
      level: level,
      bank: coachBank,
      includeHand: includeHand,
      encoreChainIndex: encoreChainIndex,
      openingPhrase: encoreOpening,
      quickie: quickie,
      intense: true,
      specialization: activeCoach.effectiveAllocation(bundle.specialization),
      humiliationCareer: humiliationCareer,
      humiliationSession: previousSessionHumiliation,
      obedience: obedienceScore,
      unlockedKeys: encoreUnlockedKeys,
      coachModeWeights: activeCoach.modeWeights,
      sessionName: t.careerSessionName(level),
      sessionNameQuickie: t.careerSessionNameQuickie(level),
      anatomy: widget.userProfile.anatomy,
      capability: CapabilityInputs(
        profile: bundle.capabilityProfile,
        sessionCeilings: previousSessionCeilings,
      ),
      scriptedBreaks: bundle.scriptedBreaks,
    );

    final camService = CameraMotionService();
    final verifier = await camService.buildVerifierIfEnabled(widget.tts);

    if (!context.mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => SessionScreen(
          session: result.session,
          tts: widget.tts,
          beep: widget.beep,
          ambience: widget.ambience,
          punishmentBundle: bundle.punishments,
          randomComments: activeCoach.composeRandomComments(bundle.comments),
          isCareer: true,
          isQuickie: quickie,
          careerLevel: level,
          traceOrigin:
              const SessionTraceOrigin(SessionTraceKind.career, encore: true),
          staminaProfile: result.staminaProfile,
          capabilityOverloadAxis: result.overloadAxis,
          capabilityProfile: bundle.capabilityProfile,
          unlockedKeys: encoreUnlockedKeys,
          includeHand: includeHand,
          phraseBank: coachBank,
          autoStart: true,
          holdVerifier: verifier,
          canSave: true,
          coachAdvancesTier: coachAdvances,
          specialization: bundle.specialization,
          miniPunishmentRate: activeCoach.miniPunishmentRate,
          coachTag: activeCoach.slug,
          seedHumiliationSession: previousSessionHumiliation,
          keepsBackgroundTier: true,
          onRequestUpgrade: (ctrl) => _handleUpgrade(ctrl, bundle, level),
          onUseMeEnded: (ctrl) => _handleUseMeEnded(ctrl, bundle, level),
          onRequestEncore: !canChainEncore
              ? null
              : (ctrl) => _handleEncore(
                    context: context,
                    bundle: bundle,
                    previousController: ctrl,
                    level: level,
                    encoreChainIndex: encoreChainIndex + 1,
                    includeHand: includeHand,
                    quickie: quickie,
                    hideTimer: hideTimer,
                  ),
          onPostChallengeRegen: (ctrl) => _handlePostChallengeRegen(
            ctrl,
            bundle,
            level,
            includeHand,
          ),
          onChallengeOutcome: (ch, _) {
            unawaited(_challengeService.incrementAttempts(ch.axis));
          },
          anatomy: widget.userProfile.anatomy,
          hideTimerOverride: hideTimer,
        ),
      ),
    );

    if (verifier != null) camService.stopSessionDetection();
    await _restoreTtsIfBackHere();

    // Le reload de `_start` précède les prefs écrites par la séance de plus.
    if (!mounted) return;
    setState(() {
      _bundleFuture = _loadBundle();
      _selectedLengthChoice = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.careerAppBarTitle),
        actions: [
          IconButton(
            tooltip: t.careerSpecializationTooltip,
            icon: const Icon(Icons.star_outline),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const SpecializationScreen(),
                ),
              );
              if (!mounted) return;
              setState(() {
                _bundleFuture = _loadBundle();
              });
            },
          ),
        ],
      ),
      body: FutureBuilder<_CareerBundle>(
        future: _bundleFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  t.careerLoadError(snapshot.error.toString()),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            );
          }
          final bundle = snapshot.data!;
          final isBacheeUnlocked =
              isSessionLengthBacheeUnlocked(bundle.totalSeconds);
          final isMoyenneUnlocked = isSessionLengthMoyenneUnlocked(
            totalSeconds: bundle.totalSeconds,
            completedSessions: bundle.completedSessions,
          );
          final isLongueUnlocked =
              isSessionLengthLongueUnlocked(bundle.totalSeconds);
          final isAleatoireUnlocked =
              isSessionLengthAleatoireUnlocked(bundle.totalSeconds);
          final persistedChoice =
              _selectedLengthChoice ?? bundle.lastLengthChoice;
          final lengthChoice = resolveSessionLengthChoice(
            persisted: persistedChoice,
            bacheeUnlocked: isBacheeUnlocked,
            moyenneUnlocked: isMoyenneUnlocked,
            longueUnlocked: isLongueUnlocked,
            aleatoireUnlocked: isAleatoireUnlocked,
          );
          // `aleatoire` a `durationSeconds == 0`, inexploitable pour la difficulté et le label.
          final lengthForDisplay = lengthChoice == SessionLengthChoice.aleatoire
              ? SessionLengthChoice.moyenne
              : lengthChoice;
          final cfg = CareerDifficultyResolver.resolveForCareer(
            sessionsCompleted: bundle.completedSessions,
            lengthChoice: lengthForDisplay,
          );
          final baseDurationLabel = lengthChoice ==
                  SessionLengthChoice.aleatoire
              ? lengthChoice.localizedDuration(context)
              : formatDurationCompact(context, lengthChoice.durationSeconds);
          final hasPauses =
              lengthChoice.hasPauses(scriptedBreaks: bundle.scriptedBreaks);
          final durationLabel = _challengesEnabled
              ? (hasPauses
                  ? t.careerDurationPlusChallengesAndPauses(baseDurationLabel)
                  : t.careerDurationPlusChallenges(baseDurationLabel))
              : (hasPauses
                  ? t.careerDurationPlusPauses(baseDurationLabel)
                  : baseDurationLabel);
          final activeCoach = _resolveCoach(bundle);
          final principal = coachService.currentTierPrincipal;
          final activeOfferedUntil = coachService.offeredUntil(activeCoach);
          final isFreeTraining = activeOfferedUntil == null &&
              !coachService.advancesTier(activeCoach);
          final limitedTimeToTry = coachService.limitedTimeToTry(activeCoach);
          final freeSpecPoints = SpecializationService.totalPointsForSeconds(
                bundle.totalSeconds,
              ) -
              bundle.specialization.totalSpent;
          final hasPendingSpecPoints = freeSpecPoints > 0;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              _SectionLabel(
                title: t.coachPickerSection,
                trailing: t.coachPickerTierLabel(coachService.currentTier),
              ),
              const SizedBox(height: 8),
              _CoachSummaryCard(
                coach: activeCoach,
                isPrincipal: !isFreeTraining,
                offeredUntil: activeOfferedUntil,
                onTap: () => _openCoachPicker(bundle),
              ),
              for (final c in limitedTimeToTry) ...[
                const SizedBox(height: 10),
                LimitedTimeCoachBanner(
                  coachName: c.name,
                  until: coachService.offeredUntil(c)!,
                  onTry: () async {
                    if (coachService.evaluate(c, playerTotalSeconds: 0) !=
                        CoachSelectionStatus.selectedLimitedTime) {
                      return;
                    }
                    await coachService.selectCoach(c);
                    if (mounted) setState(() {});
                  },
                ),
              ],
              if (isFreeTraining) ...[
                const SizedBox(height: 10),
                FreeTrainingBanner(
                  coachName: activeCoach.name,
                  principalName: principal?.name,
                  onSwitchToPrincipal: principal == null
                      ? null
                      : () async {
                          final status = coachService.evaluate(
                            principal,
                            playerTotalSeconds: await _stats.getTotalSeconds(),
                          );
                          if (status ==
                                  CoachSelectionStatus.selectedAdvancing ||
                              status ==
                                  CoachSelectionStatus.selectedFreeTraining) {
                            await coachService.selectCoach(principal);
                            if (mounted) setState(() {});
                          }
                        },
                ),
              ],
              const SizedBox(height: 24),
              if (hasPendingSpecPoints)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: FreeSpecPointsBanner(
                    count: freeSpecPoints,
                    onAllocate: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const SpecializationScreen(),
                        ),
                      );
                      if (!mounted) return;
                      // Bloc explicite : `() => x = future()` retourne le
                      // Future, ce que setState refuse.
                      setState(() {
                        _bundleFuture = _loadBundle();
                      });
                    },
                  ),
                ),
              _SectionLabel(
                title: t.careerDurationSection,
              ),
              const SizedBox(height: 8),
              _DurationPicker(
                value: lengthChoice,
                isBacheeUnlocked: isBacheeUnlocked,
                isMoyenneUnlocked: isMoyenneUnlocked,
                isLongueUnlocked: isLongueUnlocked,
                isAleatoireUnlocked: isAleatoireUnlocked,
                onChanged: (v) => setState(() => _selectedLengthChoice = v),
              ),
              const SizedBox(height: 8),
              _LevelTitleCard(
                title: localizedCareerLevelTitle(context, cfg.level),
                durationLabel: durationLabel,
              ),
              const SizedBox(height: 12),
              _InvestmentBar(
                totalSeconds: bundle.totalSeconds,
                sessionsCompleted: bundle.completedSessions,
                coaches: coachService.coaches,
              ),
              const SizedBox(height: 24),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t.careerChallengesToggle,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppTheme.textPrimary,
                  ),
                ),
                subtitle: Text(
                  t.careerChallengesDescription,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textMuted,
                  ),
                ),
                value: _challengesEnabled,
                onChanged: (v) async {
                  setState(() => _challengesEnabled = v);
                  await _challengeService.setEnabled(v);
                },
              ),
              () {
                final pendingMilestone = milestoneService.pendingFor(
                  humiliationScore: bundle.humiliationScore,
                  obedience: bundle.obedienceScore,
                  playerLevel: bundle.synthLevel,
                  allocation: bundle.specialization,
                  capabilityProfile: bundle.capabilityProfile,
                );
                final milestoneLocksHand =
                    pendingMilestone?.requiresHands ?? false;
                final subtitle = milestoneLocksHand
                    ? t.careerIncludeHandMilestoneLocked
                    : t.careerIncludeHandSubtitle;
                final value = milestoneLocksHand
                    ? true
                    : (_includeHandOverride ?? bundle.includeHand);
                return SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    t.careerIncludeHandToggle,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  value: value,
                  onChanged: milestoneLocksHand
                      ? null
                      : (v) => setState(() => _includeHandOverride = v),
                );
              }(),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: hasPendingSpecPoints ? null : () => _start(bundle),
                  child: Text(
                    t.careerStartButton,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 3,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  t.careerCompletedSessions(bundle.completedSessions),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMuted,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String title;
  final String? trailing;

  const _SectionLabel({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: AppTheme.accent,
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: const TextStyle(
              fontSize: 11,
              color: AppTheme.textMuted,
              letterSpacing: 1,
            ),
          ),
      ],
    );
  }
}

const int kSessionLengthBacheeUnlockTotalSeconds = 1800;
const int kSessionLengthMoyenneUnlockTotalSeconds = 600;
const int kSessionLengthLongueUnlockTotalSeconds = 3600;
const int kSessionLengthAleatoireUnlockTotalSeconds = 10800;

@visibleForTesting
bool isSessionLengthBacheeUnlocked(int totalSeconds) {
  return totalSeconds >= kSessionLengthBacheeUnlockTotalSeconds;
}

@visibleForTesting
bool isSessionLengthMoyenneUnlocked({
  required int totalSeconds,
  required int completedSessions,
}) {
  return completedSessions >= 1 ||
      totalSeconds >= kSessionLengthMoyenneUnlockTotalSeconds;
}

@visibleForTesting
bool isSessionLengthLongueUnlocked(int totalSeconds) {
  return totalSeconds >= kSessionLengthLongueUnlockTotalSeconds;
}

@visibleForTesting
bool isSessionLengthAleatoireUnlocked(int totalSeconds) {
  return totalSeconds >= kSessionLengthAleatoireUnlockTotalSeconds;
}

/// Switch exhaustif sans `_` : une nouvelle valeur d'enum doit casser la compilation.
@visibleForTesting
SessionLengthChoice resolveSessionLengthChoice({
  required SessionLengthChoice persisted,
  required bool bacheeUnlocked,
  required bool moyenneUnlocked,
  required bool longueUnlocked,
  required bool aleatoireUnlocked,
}) {
  return switch (persisted) {
    SessionLengthChoice.bachee =>
      bacheeUnlocked ? persisted : SessionLengthChoice.courte,
    SessionLengthChoice.moyenne =>
      moyenneUnlocked ? persisted : SessionLengthChoice.courte,
    SessionLengthChoice.longue =>
      longueUnlocked ? persisted : SessionLengthChoice.courte,
    SessionLengthChoice.aleatoire =>
      aleatoireUnlocked ? persisted : SessionLengthChoice.courte,
    SessionLengthChoice.courte => persisted,
  };
}

class _DurationPicker extends StatelessWidget {
  final SessionLengthChoice value;
  final bool isBacheeUnlocked;
  final bool isMoyenneUnlocked;
  final bool isLongueUnlocked;
  final bool isAleatoireUnlocked;
  final ValueChanged<SessionLengthChoice> onChanged;

  const _DurationPicker({
    required this.value,
    required this.isBacheeUnlocked,
    required this.isMoyenneUnlocked,
    required this.isLongueUnlocked,
    required this.isAleatoireUnlocked,
    required this.onChanged,
  });

  bool _isUnlocked(SessionLengthChoice c) {
    switch (c) {
      case SessionLengthChoice.bachee:
        return isBacheeUnlocked;
      case SessionLengthChoice.moyenne:
        return isMoyenneUnlocked;
      case SessionLengthChoice.longue:
        return isLongueUnlocked;
      case SessionLengthChoice.aleatoire:
        return isAleatoireUnlocked;
      case SessionLengthChoice.courte:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible =
        SessionLengthChoice.values.where(_isUnlocked).toList(growable: false);
    assert(
        visible.contains(value),
        '_DurationPicker.value ($value) doit être dans visible ($visible) — '
        'utiliser `resolveSessionLengthChoice` côté caller');
    return Row(
      children: [
        for (var i = 0; i < visible.length; i++) ...[
          Expanded(
            child: _DurationChoiceCard(
              label: visible[i].localizedLabel(context),
              duration: visible[i].localizedDuration(context),
              selected: visible[i] == value,
              onTap: () => onChanged(visible[i]),
            ),
          ),
          if (i != visible.length - 1) const SizedBox(width: 8),
        ],
      ],
    );
  }
}

class _DurationChoiceCard extends StatelessWidget {
  final String label;
  final String duration;
  final bool selected;
  final VoidCallback onTap;

  const _DurationChoiceCard({
    required this.label,
    required this.duration,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const accent = AppTheme.accent;
    final bg = selected ? accent.withValues(alpha: 0.18) : AppTheme.surface;
    final borderColor = selected ? accent : accent.withValues(alpha: 0.25);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: selected ? 1.6 : 1),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              duration,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _LevelTitleCard extends StatelessWidget {
  final String title;
  final String durationLabel;

  const _LevelTitleCard({
    required this.title,
    required this.durationLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTheme.accent.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.workspace_premium_outlined,
              color: AppTheme.accent, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  durationLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InvestmentBar extends StatelessWidget {
  final int totalSeconds;
  final int sessionsCompleted;
  final List<Coach> coaches;

  const _InvestmentBar({
    required this.totalSeconds,
    required this.sessionsCompleted,
    required this.coaches,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);

    final principals = [...coaches.where((c) => c.isPrincipal)]..sort((a, b) =>
        a.requirements.minPlayerSeconds
            .compareTo(b.requirements.minPlayerSeconds));

    Coach? nextCoach;
    for (final c in principals) {
      if (c.requirements.minPlayerSeconds > totalSeconds) {
        nextCoach = c;
        break;
      }
    }

    final visiblePrincipals = nextCoach == null
        ? principals
        : principals
            .where((c) =>
                c.requirements.minPlayerSeconds <=
                nextCoach!.requirements.minPlayerSeconds)
            .toList();

    final lastSeuil = visiblePrincipals.isEmpty
        ? 1
        : visiblePrincipals.last.requirements.minPlayerSeconds;
    final barMaxSeconds = lastSeuil;
    final clampedSeconds = totalSeconds.clamp(0, barMaxSeconds);
    final progress = barMaxSeconds == 0 ? 0.0 : clampedSeconds / barMaxSeconds;

    final timeLabel = formatDurationCompact(context, totalSeconds);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTheme.accent.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule, color: AppTheme.accent, size: 18),
              const SizedBox(width: 8),
              Text(
                timeLabel,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '· ${t.careerInvestmentSessions(sessionsCompleted)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              return SizedBox(
                height: 24,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: AppTheme.textMuted.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: progress.clamp(0.0, 1.0),
                      child: Container(
                        height: 6,
                        decoration: BoxDecoration(
                          color: AppTheme.accent,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    for (final c in visiblePrincipals)
                      _TierMarker(
                        leftPx: barMaxSeconds == 0
                            ? 0
                            : (w *
                                    c.requirements.minPlayerSeconds /
                                    barMaxSeconds)
                                .clamp(0.0, w),
                        unlocked:
                            c.requirements.minPlayerSeconds <= totalSeconds,
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Text(
            nextCoach == null
                ? t.careerInvestmentAllUnlocked
                : t.careerInvestmentNextCoach(
                    nextCoach.name,
                    formatDurationCompact(
                      context,
                      nextCoach.requirements.minPlayerSeconds - totalSeconds,
                    ),
                  ),
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _TierMarker extends StatelessWidget {
  final double leftPx;
  final bool unlocked;

  const _TierMarker({required this.leftPx, required this.unlocked});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: leftPx - 4, // centre la pastille sur le seuil
      child: Container(
        width: 8,
        height: 12,
        decoration: BoxDecoration(
          color: unlocked
              ? AppTheme.accent
              : AppTheme.textMuted.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _CoachSummaryCard extends StatelessWidget {
  final Coach coach;
  final bool isPrincipal;
  final DateTime? offeredUntil;
  final VoidCallback onTap;

  const _CoachSummaryCard({
    required this.coach,
    required this.isPrincipal,
    required this.offeredUntil,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final accent = isPrincipal ? AppTheme.accent : const Color(0xFFE8B33A);
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              CoachPortrait(
                coach: coach,
                height: 64,
                width: 46,
                borderRadius: BorderRadius.circular(10),
                accent: accent,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      coach.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      offeredUntil != null
                          ? t.coachSummaryLimitedTime(
                              coach.title, offeredUntil!)
                          : isPrincipal
                              ? t.coachSummaryPrincipal(coach.title, coach.tier)
                              : t.coachSummaryFree(coach.title),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppTheme.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _CareerBundle {
  final PhraseBank bank;
  final PunishmentBundle punishments;
  final RandomCommentsBundle comments;
  final int completedSessions;
  final bool includeHand;
  final SpecializationAllocation specialization;

  final int synthLevel;

  final double humiliationScore;

  final double obedienceScore;

  final CapabilityProfile capabilityProfile;

  final bool challengesEnabled;

  final bool challengeTutorialSeen;

  final SessionLengthChoice lastLengthChoice;

  final int totalSeconds;

  /// Pas pour les régens mi-séance : elles remplacent `_session` en vol, sans break.
  final bool scriptedBreaks;

  const _CareerBundle({
    required this.bank,
    required this.punishments,
    required this.comments,
    required this.completedSessions,
    required this.includeHand,
    required this.specialization,
    required this.humiliationScore,
    required this.obedienceScore,
    required this.capabilityProfile,
    required this.challengesEnabled,
    required this.challengeTutorialSeen,
    required this.lastLengthChoice,
    required this.totalSeconds,
    required this.synthLevel,
    required this.scriptedBreaks,
  });
}
