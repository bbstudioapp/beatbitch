import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('le manifest principal déclare la requête de visibilité du service TTS',
      () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync()
        .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
    final queries = RegExp(r'<queries>(.*?)</queries>', dotAll: true)
        .allMatches(manifest)
        .map((m) => m.group(1)!)
        .join();
    final actions = RegExp(r'<intent>(.*?)</intent>', dotAll: true)
        .allMatches(queries)
        .expand((m) =>
            RegExp(r'<action\s+android:name="([^"]+)"').allMatches(m.group(1)!))
        .map((m) => m.group(1));

    expect(actions, contains('android.intent.action.TTS_SERVICE'));
  });
}
