import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/anatomy_profile.dart';
import 'locale_service.dart';

class UserProfileService extends ChangeNotifier {
  static const String _prenomKey = 'user_profile_prenom';
  static const String _customNicknamesKey = 'user_profile_custom_nicknames';
  static const String _disabledDefaultsKey =
      'user_profile_disabled_default_nicknames';
  static const String _nicknamesAssetPathDefault = 'assets/nicknames.json';
  static const String _anatomyHasBallsKey = 'profile.anatomy.has_balls';

  String _nicknamesAssetPathFor(String lang) =>
      lang == 'fr' ? _nicknamesAssetPathDefault : 'assets/nicknames_$lang.json';

  static const String _emptyFallback = 'salope';

  final Random _rng;

  String? _prenom;
  List<String> _defaultNicknames = const [];
  List<String> _customNicknames = const [];
  Set<String> _disabledDefaults = const {};
  bool _anatomyHasBalls = true;
  bool _loaded = false;
  String? _defaultsLoadedFor;
  late final VoidCallback _localeListener = _onLocaleChanged;

  UserProfileService({Random? rng}) : _rng = rng ?? Random() {
    LocaleService.instance.addListener(_localeListener);
  }

  @override
  void dispose() {
    LocaleService.instance.removeListener(_localeListener);
    super.dispose();
  }

  String? get prenom => _prenom;
  List<String> get defaultNicknames => List.unmodifiable(_defaultNicknames);
  List<String> get customNicknames => List.unmodifiable(_customNicknames);
  Set<String> get disabledDefaults => Set.unmodifiable(_disabledDefaults);

  AnatomyProfile get anatomy => AnatomyProfile(hasBalls: _anatomyHasBalls);

  List<String> get activePool {
    final pool = <String>[];
    if (_prenom != null && _prenom!.isNotEmpty) pool.add(_prenom!);
    for (final n in _defaultNicknames) {
      if (!_disabledDefaults.contains(n)) pool.add(n);
    }
    pool.addAll(_customNicknames);
    return pool;
  }

  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();

    _prenom = prefs.getString(_prenomKey);
    _customNicknames = prefs.getStringList(_customNicknamesKey) ?? const [];
    _disabledDefaults =
        (prefs.getStringList(_disabledDefaultsKey) ?? const []).toSet();
    _anatomyHasBalls = _hasBallsFrom(prefs);

    await _loadDefaultsForCurrentLocale();

    _loaded = true;
    notifyListeners();
  }

  Future<void> _loadDefaultsForCurrentLocale() async {
    final lang = LocaleService.instance.languageCode;
    try {
      final path = _nicknamesAssetPathFor(lang);
      String raw;
      try {
        raw = await rootBundle.loadString(path);
      } catch (_) {
        raw = await rootBundle.loadString(_nicknamesAssetPathDefault);
      }
      final decoded = json.decode(raw) as Map<String, dynamic>;
      final list = (decoded['default_nicknames'] as List?)
              ?.whereType<String>()
              .toList() ??
          const [];
      _defaultNicknames = list;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[UserProfile] chargement surnoms défaut KO : $e');
      }
      _defaultNicknames = const [];
    }
    _defaultsLoadedFor = lang;
  }

  void _onLocaleChanged() {
    final lang = LocaleService.instance.languageCode;
    if (_defaultsLoadedFor == lang) return;
    unawaited(() async {
      await _loadDefaultsForCurrentLocale();
      notifyListeners();
    }());
  }

  Future<void> setPrenom(String? value) async {
    final cleaned = value?.trim();
    _prenom = (cleaned == null || cleaned.isEmpty) ? null : cleaned;
    final prefs = await SharedPreferences.getInstance();
    if (_prenom == null) {
      await prefs.remove(_prenomKey);
    } else {
      await prefs.setString(_prenomKey, _prenom!);
    }
    notifyListeners();
  }

  Future<void> addCustomNickname(String value) async {
    final cleaned = value.trim();
    if (cleaned.isEmpty) return;
    if (_customNicknames.contains(cleaned)) return;
    _customNicknames = [..._customNicknames, cleaned];
    await _persistCustom();
    notifyListeners();
  }

  Future<void> removeCustomNickname(String value) async {
    if (!_customNicknames.contains(value)) return;
    _customNicknames =
        _customNicknames.where((n) => n != value).toList(growable: false);
    await _persistCustom();
    notifyListeners();
  }

  Future<void> setDefaultEnabled(String nickname, bool enabled) async {
    final next = Set<String>.from(_disabledDefaults);
    if (enabled) {
      next.remove(nickname);
    } else {
      next.add(nickname);
    }
    if (next.length == _disabledDefaults.length &&
        next.containsAll(_disabledDefaults)) {
      return;
    }
    _disabledDefaults = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_disabledDefaultsKey, _disabledDefaults.toList());
    notifyListeners();
  }

  Future<void> _persistCustom() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_customNicknamesKey, _customNicknames);
  }

  static bool _hasBallsFrom(SharedPreferences prefs) =>
      prefs.getBool(_anatomyHasBallsKey) ?? true;

  static Future<AnatomyProfile> loadPersistedAnatomy() async {
    final prefs = await SharedPreferences.getInstance();
    return AnatomyProfile(hasBalls: _hasBallsFrom(prefs));
  }

  Future<void> setAnatomyHasBalls(bool value) async {
    if (_anatomyHasBalls == value) return;
    _anatomyHasBalls = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_anatomyHasBallsKey, value);
    notifyListeners();
  }

  String pickName() {
    final pool = activePool;
    if (pool.isEmpty) return _emptyFallback;
    return pool[_rng.nextInt(pool.length)];
  }

  String resolve(String text) {
    if (!text.contains('{')) return text;
    return text.replaceAllMapped(
      RegExp(r'\s?\{\s*name\s*\}', caseSensitive: false),
      (m) {
        if (_rng.nextBool()) return '';
        final hadSpace = m.group(0)?.startsWith(' ') ?? false;
        return hadSpace ? ' ${pickName()}' : pickName();
      },
    ).replaceAll(RegExp(r'\s?\{\s*coach\s*\}', caseSensitive: false), '');
  }
}
