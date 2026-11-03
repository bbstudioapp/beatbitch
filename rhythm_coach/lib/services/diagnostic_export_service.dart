import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../career/models/coach_catalog.dart';
import '../career/models/specialization.dart';
import '../models/badge.dart';
import 'capability_axis.dart';
import 'capability_history.dart';
import 'diagnostic_export_integrity.dart';
import 'locale_service.dart';
import 'profile_reconciliation.dart';
import 'proven_depth_reconciliation.dart';
import 'session_trace.dart';
import 'tts_service.dart';

class DiagnosticExportOptions {
  final bool includeNicknames;

  /// Null : la section est absente de l'export.
  final List<Map<String, dynamic>>? sessionTraces;

  const DiagnosticExportOptions({
    this.includeNicknames = false,
    this.sessionTraces,
  });
}

class DiagnosticExportService {
  /// À bumper sur un changement incompatible seulement : une section ajoutée n'en est pas un.
  static const int schemaVersion = 1;

  final SharedPreferences _prefs;
  final PackageInfo _packageInfo;
  final String _platform;
  final String _locale;
  final DateTime _exportedAt;

  DiagnosticExportService({
    required SharedPreferences prefs,
    required PackageInfo packageInfo,
    required String platform,
    required String locale,
    DateTime? exportedAt,
  })  : _prefs = prefs,
        _packageInfo = packageInfo,
        _platform = platform,
        _locale = locale,
        _exportedAt = (exportedAt ?? DateTime.now()).toUtc();

  static Future<DiagnosticExportService> create({DateTime? exportedAt}) async {
    final prefs = await SharedPreferences.getInstance();
    final info = await PackageInfo.fromPlatform();
    return DiagnosticExportService(
      prefs: prefs,
      packageInfo: info,
      platform: _detectPlatform(),
      locale: LocaleService.instance.languageCode,
      exportedAt: exportedAt,
    );
  }

  static String _detectPlatform() {
    if (kIsWeb) return 'web';
    return defaultTargetPlatform.name;
  }

  String defaultFilename() {
    final d = _exportedAt;
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp = '${d.year.toString().padLeft(4, '0')}'
        '${two(d.month)}${two(d.day)}-'
        '${two(d.hour)}${two(d.minute)}${two(d.second)}';
    return 'beatbitch-export-$stamp.json';
  }

  /// `integrity` détecte une corruption, n'authentifie rien : hors ligne, aucun secret partagé.
  Map<String, dynamic> buildPayload(DiagnosticExportOptions options) {
    final payload = <String, dynamic>{
      'schemaVersion': schemaVersion,
      'exportedAt': _exportedAt.toIso8601String(),
      'appVersion': '${_packageInfo.version}+${_packageInfo.buildNumber}',
      'platform': _platform,
      'locale': _locale,
      'career': _career(),
      'specialization': _specialization(),
      'stats': _stats(),
      'humiliation': _humiliation(),
      'obedience': _obedience(),
      'capabilities': _capabilities(),
      'capabilityHistory': CapabilityHistory.toJson(
          CapabilityHistory.read(_prefs),
          dayOnly: true),
      'milestones': _milestones(),
      'badges': _badges(),
      'coach': _coach(),
      'anatomy': _anatomy(),
      'voice': _voice(),
      if (options.includeNicknames) 'nicknames': _nicknames(),
      if (options.sessionTraces != null)
        'sessionTraces': <String, dynamic>{
          'v': SessionTraceRecorder.formatVersion,
          'sessions': options.sessionTraces,
        },
      'surprise': _surprise(),
      'settings': _settings(),
      'savedSessions': _savedSessions(),
      'customConfigs': _customConfigs(),
      'consent': _consent(),
      'reconciliation': _reconciliation(),
    };
    payload['integrity'] = <String, dynamic>{
      'algorithm': DiagnosticExportIntegrity.algorithm,
      'value': DiagnosticExportIntegrity.compute(payload),
      'scope': 'sha256 of the canonical JSON of every other top-level field '
          '(keys sorted alphabetically at every depth, no whitespace).',
    };
    return payload;
  }

  /// Le détail des séances n'est pas indenté : il ferait l'essentiel du poids.
  String buildJson(DiagnosticExportOptions options) {
    const indented = JsonEncoder.withIndent('  ');
    String field(String key, Object? value) {
      final json = key == 'sessionTraces'
          ? jsonEncode(value)
          : indented.convert(value).replaceAll('\n', '\n  ');
      return '  ${jsonEncode(key)}: $json';
    }

    final fields = [
      for (final e in buildPayload(options).entries) field(e.key, e.value),
    ];
    return '{\n${fields.join(',\n')}\n}';
  }

  static const String voiceShareKind = 'beatbitch-voice-settings';

  Map<String, dynamic> buildVoiceSharePayload() => <String, dynamic>{
        'kind': voiceShareKind,
        'appVersion': '${_packageInfo.version}+${_packageInfo.buildNumber}',
        'platform': _platform,
        'voice': _voice(),
      };

  String buildVoiceShareJson() {
    return const JsonEncoder.withIndent('  ').convert(buildVoiceSharePayload());
  }

  String voiceShareFilename() => 'beatbitch-voices-$_locale.json';

  static bool verifyIntegrity(Map<String, dynamic> payload) =>
      DiagnosticExportIntegrity.verify(payload);

  Map<String, dynamic> _career() => <String, dynamic>{
        'maxLevel': _prefs.getInt('career.max_level') ?? 1,
        'lastLevel': _prefs.getInt('career.last_level'),
        'completedSessions': _prefs.getInt('career.completed_sessions') ?? 0,
        'includeHand': _prefs.getBool('career.include_hand') ?? true,
      };

  Map<String, dynamic> _specialization() => <String, dynamic>{
        'points': <String, int>{
          for (final b in SpecializationBranch.values)
            b.name: _prefs.getInt('specialization.points.${b.name}') ?? 0,
        },
        'lastRespecMs': _prefs.getInt('specialization.last_respec_ms'),
        'respecCount': _prefs.getInt('specialization.respec_count') ?? 0,
      };

  Map<String, dynamic> _stats() => <String, dynamic>{
        'totalSeconds': _prefs.getInt('stats.total_seconds') ?? 0,
        'throatfucks': _prefs.getInt('stats.throatfucks') ?? 0,
        'biffles': _prefs.getInt('stats.biffles') ?? 0,
        'holdThroatSeconds': _prefs.getInt('stats.hold_throat_seconds') ?? 0,
        'holdFullSeconds': _prefs.getInt('stats.hold_full_seconds') ?? 0,
        'sessionsCompleted': _prefs.getInt('stats.sessions_completed') ?? 0,
        'sessionsNoFailStreak':
            _prefs.getInt('stats.sessions_no_fail_streak') ?? 0,
        'modesUsedMask': _prefs.getInt('stats.modes_used_mask') ?? 0,
        'maxHoldFullAtomic': _prefs.getInt('stats.max_hold_full_atomic') ?? 0,
        'maxUseMeSec': _prefs.getInt('stats.max_use_me_sec') ?? 0,
        'lastSessionDay': _prefs.getInt('stats.last_session_day'),
        'dailyStreak': _prefs.getInt('stats.daily_streak') ?? 0,
        'encoresAsked': _prefs.getInt('stats.encores_asked') ?? 0,
        'quickiesCompleted': _prefs.getInt('stats.quickies_completed') ?? 0,
        'sabbatSessions': _prefs.getInt('stats.sabbat_sessions') ?? 0,
        'finalsBouchePleine': _prefs.getInt('stats.finals_bouche_pleine') ?? 0,
        'finalsRepeinte': _prefs.getInt('stats.finals_repeinte') ?? 0,
        'finalsGobeuse': _prefs.getInt('stats.finals_gobeuse') ?? 0,
        'postFinalsNettoyeuse':
            _prefs.getInt('stats.post_finals_nettoyeuse') ?? 0,
        'postFinalsSuppliante':
            _prefs.getInt('stats.post_finals_suppliante') ?? 0,
      };

  Map<String, dynamic> _humiliation() => <String, dynamic>{
        'careerScore': _prefs.getDouble('stats.humiliation_level') ?? 0.0,
      };

  Map<String, dynamic> _obedience() => <String, dynamic>{
        'level': _prefs.getDouble('stats.obedience_level') ?? 0.0,
      };

  Map<String, dynamic> _capabilities() {
    final axes = <String, dynamic>{};
    for (final axis in CapabilityAxis.values) {
      final base = 'cap.${axis.storageKey}';
      final best = _prefs.getDouble('$base.best');
      final comfort = _prefs.getDouble('$base.comfort');
      final sr = _prefs.getDouble('$base.sr');
      final seen = _prefs.getInt('$base.seen');
      if (best == null && comfort == null && sr == null && seen == null) {
        continue;
      }
      axes[axis.storageKey] = <String, dynamic>{
        'best': best,
        'comfort': comfort,
        'successRate': sr,
        'lastSeenSession': seen,
      };
    }
    return <String, dynamic>{
      'axes': axes,
      'legacyMigrated': _prefs.getBool('cap.legacy_migrated') ?? false,
      'useMeHeldMigrated': _prefs.getBool('cap.use_me_held_migrated') ?? false,
    };
  }

  Map<String, dynamic> _milestones() => <String, dynamic>{
        'completed':
            _decodeJsonList(_prefs.getString('career.milestones_completed')),
        'retries': _decodeJsonMap(_prefs.getString('career.milestone_retries')),
        'candidacySeen':
            _decodeJsonMap(_prefs.getString('career.milestone_candidacy_seen')),
      };

  Map<String, dynamic> _badges() {
    final out = <String, dynamic>{};
    for (final family in BadgeFamily.values) {
      final stored = _prefs.getInt('badge.tier.${family.name}');
      if (stored == null) continue;
      final tier = (stored >= 0 && stored < BadgeTier.values.length)
          ? BadgeTier.values[stored].name
          : 'unknown';
      out[family.name] = tier;
    }
    return out;
  }

  Map<String, dynamic> _coach() => <String, dynamic>{
        'currentTier': _prefs.getInt('coach.current_tier'),
        'selectedId': _prefs.getString('coach.selected_id'),
        'unlockedIds':
            _prefs.getStringList('coach.unlocked_ids') ?? const <String>[],
      };

  Map<String, dynamic> _anatomy() => <String, dynamic>{
        'hasBalls': _prefs.getBool('profile.anatomy.has_balls') ?? true,
      };

  /// Clés composées via [TtsService], jamais parsées : un `coachId` peut contenir un point.
  Map<String, dynamic> _voice() {
    // Ordre déterministe obligatoire : le checksum ne trie pas les listes.
    final languages = <String>[
      _locale,
      for (final l in kSupportedLocales)
        if (l.languageCode != _locale) l.languageCode,
    ];
    final defaults = <Map<String, dynamic>>[];
    for (final lang in languages) {
      final stored = _prefs.getString(TtsService.userVoiceKey(lang));
      if (stored == null && lang != _locale) continue;
      defaults.add(_voiceEntry(lang, stored));
    }
    final coaches = <Map<String, dynamic>>[];
    for (final coach in CoachCatalog.defaults) {
      for (final lang in languages) {
        final stored =
            _prefs.getString(TtsService.coachVoiceKey(coach.id, lang));
        if (stored == null && lang != _locale) continue;
        coaches.add(<String, dynamic>{
          'coachId': coach.id,
          'coachName': coach.name,
          ..._voiceEntry(lang, stored),
          'rate': _prefs.getDouble(TtsService.coachRateKey(coach.id)),
          'pitch': _prefs.getDouble(TtsService.coachPitchKey(coach.id)),
        });
      }
    }
    return <String, dynamic>{
      'activeLanguage': _locale,
      // Doit rester aligné sur `TtsService.supportsVoiceSelection`.
      'selectionSupported': _platform != 'linux',
      'rate': _prefs.getDouble(TtsService.userRateKey),
      'pitch': _prefs.getDouble(TtsService.userPitchKey),
      'default': defaults,
      'coaches': coaches,
    };
  }

  Map<String, dynamic> _voiceEntry(String language, String? voice) =>
      <String, dynamic>{
        'language': language,
        'voice': voice,
        'source': voice == null ? 'automatic' : 'chosen',
        if (voice != null) 'platform': _platform,
      };

  Map<String, dynamic> _nicknames() => <String, dynamic>{
        'prenom': _prefs.getString('user_profile_prenom'),
        'custom': _prefs.getStringList('user_profile_custom_nicknames') ??
            const <String>[],
        'disabledDefaults':
            _prefs.getStringList('user_profile_disabled_default_nicknames') ??
                const <String>[],
      };

  Map<String, dynamic> _surprise() => <String, dynamic>{
        'enabled': _prefs.getBool('surprise.enabled') ?? false,
        'windowSeconds': _prefs.getInt('surprise.window_seconds'),
        'alertCount': _prefs.getInt('surprise.alert_count'),
        'durationMinSeconds': _prefs.getInt('surprise.duration_min_s'),
        'durationMaxSeconds': _prefs.getInt('surprise.duration_max_s'),
      };

  Map<String, dynamic> _settings() => <String, dynamic>{
        'showStaminaBar': _prefs.getBool('debug.show_stamina_bar') ?? false,
        'showTimer': _prefs.getBool('debug.show_timer') ?? false,
        'showHumiliationBar':
            _prefs.getBool('debug.show_humiliation_bar') ?? false,
        'showObedienceBar': _prefs.getBool('debug.show_obedience_bar') ?? false,
        'showSalivaBar': _prefs.getBool('debug.show_saliva_bar') ?? false,
        'showSessionControls':
            _prefs.getBool('debug.show_session_controls') ?? false,
        'showModeBadge': _prefs.getBool('debug.show_mode_badge') ?? false,
        'cameraHoldCheck': _prefs.getBool('debug.camera_hold_check') ?? false,
        'skipSessionButton':
            _prefs.getBool('debug.skip_session_button') ?? false,
        'showBackgroundMedia':
            _prefs.getBool('pref.show_background_media') ?? true,
        'showSessionRemainingTime':
            _prefs.getBool('pref.show_session_remaining_time') ?? false,
      };

  /// Côté natif, `saved_sessions/` vit sur disque : seul l'index web est en prefs.
  Map<String, dynamic> _savedSessions() {
    final webIdx =
        _prefs.getStringList('saved_sessions.index') ?? const <String>[];
    return <String, dynamic>{
      'webIndexCount': webIdx.length,
    };
  }

  /// Côté natif, les configs Custom vivent sur disque : seul l'index web est en prefs.
  Map<String, dynamic> _customConfigs() {
    final webIdx =
        _prefs.getStringList('custom_configs.index') ?? const <String>[];
    return <String, dynamic>{
      'lastConfigId': _prefs.getString('custom.last_config_id'),
      'webIndexCount': webIdx.length,
    };
  }

  Map<String, dynamic> _consent() => <String, dynamic>{
        'adultConsentAccepted':
            _prefs.getBool('app.adult_consent_accepted') ?? false,
        'onboardingShown': _prefs.getBool('onboarding.shown') ?? false,
      };

  Map<String, dynamic> _reconciliation() {
    final report = ProfileReconciliation.storedReport(_prefs);
    final depthReport = ProvenDepthReconciliation.storedReport(_prefs);
    return <String, dynamic>{
      'bpmRunawayV1': <String, dynamic>{
        'ran': _prefs.getBool(ProfileReconciliation.flagKey) ?? false,
        'ranAt': _prefs.getString(ProfileReconciliation.ranAtKey),
        if (report != null) 'changes': report.toJson(),
      },
      'provenDepthV1': <String, dynamic>{
        'ran': _prefs.getBool(ProvenDepthReconciliation.flagKey) ?? false,
        'ranAt': _prefs.getString(ProvenDepthReconciliation.ranAtKey),
        if (depthReport != null) 'changes': depthReport.toJson(),
      },
    };
  }

  static List<dynamic> _decodeJsonList(String? raw) {
    if (raw == null || raw.isEmpty) return const <dynamic>[];
    try {
      final v = json.decode(raw);
      if (v is List) return v;
    } catch (_) {
      // Un champ corrompu ne doit pas faire échouer tout l'export.
    }
    return const <dynamic>[];
  }

  static Map<String, dynamic> _decodeJsonMap(String? raw) {
    if (raw == null || raw.isEmpty) return const <String, dynamic>{};
    try {
      final v = json.decode(raw);
      if (v is Map) return Map<String, dynamic>.from(v);
    } catch (_) {
      // idem.
    }
    return const <String, dynamic>{};
  }
}
