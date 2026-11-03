import 'package:flutter_test/flutter_test.dart';

import 'surprise_anatomie_banc.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    amorcerProfil(hasBalls: true);
    installerCanaux();
  });
  tearDown(retirerCanaux);

  testWidgets('séance surprise, profil avec boules : le même banc en sert',
      (tester) async {
    final screen = await lancerSurprise(tester);

    expect(stepsSurLesBoules(screen.session), isNotEmpty);
    expect(screen.anatomy?.hasBalls ?? true, isTrue);

    await fermer(tester);
  });
}
