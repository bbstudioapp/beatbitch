import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../models/punishment.dart';
import 'locale_service.dart';

class PunishmentLoader {
  static const String _assetPathDefault = 'assets/punishments.json';

  Future<PunishmentBundle> load({Locale? locale}) async {
    final lang = (locale ?? LocaleService.instance.current).languageCode;
    final (raw, resolvedLang) = await _loadWithFallback(lang);
    final data = json.decode(raw) as Map<String, dynamic>;

    final declared = (data['lang'] as String?) ?? 'fr';
    if (declared != lang && kDebugMode) {
      debugPrint(
        '[PunishmentLoader] lang=$lang demandée → chargé lang=$resolvedLang (déclaré=$declared)',
      );
    }

    final phrases = (data['fail_phrases'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();

    final swallowPhrases =
        (data['fail_phrases_swallow'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList();

    final punishments = (data['punishments'] as List<dynamic>? ?? const [])
        .map((e) => Punishment.fromJson(e as Map<String, dynamic>))
        .toList();

    final miniPunishments =
        (data['mini_punishments'] as List<dynamic>? ?? const [])
            .map((e) => Punishment.fromJson(e as Map<String, dynamic>))
            .toList();

    return PunishmentBundle(
      failPhrases: phrases,
      failPhrasesSwallow: swallowPhrases,
      punishments: punishments,
      miniPunishments: miniPunishments,
    );
  }

  String _resolvePath(String lang) {
    if (lang == 'fr') return _assetPathDefault;
    return 'assets/punishments_$lang.json';
  }

  Future<(String raw, String lang)> _loadWithFallback(String lang) async {
    for (final candidate in <String>{lang, 'en', 'fr'}) {
      try {
        final raw = await rootBundle.loadString(_resolvePath(candidate));
        return (raw, candidate);
      } catch (_) {
        continue;
      }
    }
    throw StateError(
        'Aucun fichier punishments trouvé (essayé: $lang, en, fr)');
  }
}

class PunishmentBundle {
  final List<String> failPhrases;

  final List<String> failPhrasesSwallow;

  final List<Punishment> punishments;

  final List<Punishment> miniPunishments;

  const PunishmentBundle({
    required this.failPhrases,
    this.failPhrasesSwallow = const [],
    required this.punishments,
    this.miniPunishments = const [],
  });

  bool get isEmpty => failPhrases.isEmpty || punishments.isEmpty;
}
