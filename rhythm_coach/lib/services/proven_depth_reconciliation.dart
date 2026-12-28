import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/session_step.dart';
import 'capability_axis.dart';
import 'capability_service.dart';
import 'profile_reconciliation.dart';

class ProvenDepthReconciliation {
  static const String flagKey = 'profile.reconcile.proven_depth.v1';
  static const String reportKey = 'profile.reconcile.proven_depth.v1.report';
  static const String ranAtKey = 'profile.reconcile.proven_depth.v1.at';

  static const int minHoldFullSeconds = 600;
  static const double holdFullComfortShare = 0.70;

  static const String _kHoldFullSeconds = 'stats.hold_full_seconds';
  static const String _kMaxHoldFullAtomic = 'stats.max_hold_full_atomic';

  /// Ne propage rien : une exception ici empêcherait l'app de démarrer.
  static Future<ProfileReconciliationReport?> runIfNeeded() async {
    try {
      return await _resolveAndApply()
          .timeout(ProfileReconciliation.startupBudget);
    } on Object catch (e) {
      debugPrint('ProvenDepthReconciliation: passe abandonnée ($e)');
      return null;
    }
  }

  static Future<ProfileReconciliationReport?> _resolveAndApply() async {
    final prefs = await SharedPreferences.getInstance();
    return applyTo(prefs);
  }

  @visibleForTesting
  static Future<ProfileReconciliationReport?> applyTo(
    SharedPreferences prefs,
  ) async {
    if (prefs.get(flagKey) == true) return null;

    final fixes = <_AxisFix>[];
    if (_qualifies(prefs)) {
      final depth = _depthFix(prefs);
      if (depth != null) fixes.add(depth);
      final holdFull = _holdFullFix(prefs);
      if (holdFull != null) fixes.add(holdFull);
    }

    for (final fix in fixes) {
      final base = 'cap.${fix.axis.storageKey}';
      final r = fix.report;
      if (r.bestAfter != r.bestBefore) {
        await prefs.setDouble('$base.best', r.bestAfter!);
      }
      if (r.comfortAfter != r.comfortBefore) {
        await prefs.setDouble('$base.comfort', r.comfortAfter!);
      }
      if (r.successRateAfter != r.successRateBefore) {
        await prefs.setDouble('$base.sr', r.successRateAfter!);
      }
    }

    final report = ProfileReconciliationReport(
      axes: <String, ReconciledAxis>{
        for (final fix in fixes) fix.axis.storageKey: fix.report,
      },
    );
    if (!report.isEmpty) {
      await prefs.setString(reportKey, jsonEncode(report.toJson()));
    }
    await prefs.setString(ranAtKey, DateTime.now().toUtc().toIso8601String());
    // En dernier : une passe interrompue avant se rejoue au lancement suivant.
    await prefs.setBool(flagKey, true);
    return report;
  }

  static ProfileReconciliationReport? storedReport(SharedPreferences prefs) {
    final raw = prefs.getString(reportKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return ProfileReconciliationReport.fromJson(
        decoded.cast<String, dynamic>(),
      );
    } on FormatException {
      return null;
    }
  }

  static bool _qualifies(SharedPreferences prefs) {
    final best = _readDouble(
        prefs,
        'cap.${CapabilityAxis.rhythmDepthMax.storageKey}'
        '.best');
    final holdFull = _readDouble(prefs, _kHoldFullSeconds);
    return best != null &&
        best >= Position.full.index &&
        holdFull != null &&
        holdFull >= minHoldFullSeconds;
  }

  static _AxisFix? _depthFix(SharedPreferences prefs) {
    const axis = CapabilityAxis.rhythmDepthMax;
    final base = 'cap.${axis.storageKey}';
    final best = _readDouble(prefs, '$base.best');
    final comfort = _readDouble(prefs, '$base.comfort');
    final sr =
        _readDouble(prefs, '$base.sr') ?? CapabilityService.defaultSuccessRate;
    final comfortAfter = Position.full.index.toDouble();
    final srAfter = sr < CapabilityRegulator.kDepthCranGate
        ? CapabilityRegulator.kDepthCranGate
        : sr;
    if (comfort == comfortAfter && srAfter == sr) return null;
    return (
      axis: axis,
      report: ReconciledAxis(
        bestBefore: best,
        bestAfter: best,
        comfortBefore: comfort,
        comfortAfter: comfortAfter,
        successRateBefore: sr,
        successRateAfter: srAfter,
      ),
    );
  }

  static _AxisFix? _holdFullFix(SharedPreferences prefs) {
    const axis = CapabilityAxis.holdFullStreak;
    final base = 'cap.${axis.storageKey}';
    final best = _readDouble(prefs, '$base.best');
    final comfort = _readDouble(prefs, '$base.comfort');
    final atomic = _readDouble(prefs, _kMaxHoldFullAtomic) ?? 0;
    final record = best != null && best > atomic ? best : atomic;
    // `best` suit le record : sinon le plafond `best × kSurchargeMax` du
    // régulateur rabat ce comfort au premier commit.
    if (record <= 0) return null;
    final floor = record * holdFullComfortShare;
    final comfortAfter = comfort != null && comfort > floor ? comfort : floor;
    if (comfortAfter == comfort && record == best) return null;
    final sr = _readDouble(prefs, '$base.sr');
    return (
      axis: axis,
      report: ReconciledAxis(
        bestBefore: best,
        bestAfter: record,
        comfortBefore: comfort,
        comfortAfter: comfortAfter,
        successRateBefore: sr,
        successRateAfter: sr,
      ),
    );
  }

  /// Un type persisté inattendu vaut « absent » : `getDouble` y jetterait.
  static double? _readDouble(SharedPreferences prefs, String key) {
    final raw = prefs.get(key);
    return raw is num ? raw.toDouble() : null;
  }
}

typedef _AxisFix = ({CapabilityAxis axis, ReconciledAxis report});
