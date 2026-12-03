import 'package:asso/app/core/i18n/app_translations.dart';
import 'package:asso/app/modules/immo/widgets/immo_sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// Nombre de morceaux d'un terrain : saisie directe, bornée par le disponible.
void main() {
  late AppTranslations translations;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    translations = await AppTranslations.load();
  });
  tearDown(Get.reset);

  Future<List<int>> pump(WidgetTester tester, {int max = 20000}) async {
    final values = <int>[];
    var value = 1;
    await tester.pumpWidget(
      GetMaterialApp(
        translations: translations,
        locale: const Locale('fr', 'FR'),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                ImmoQuantityInput(
                  label: 'Nombre de morceaux',
                  value: value,
                  max: max,
                  onChanged: (v) => setState(() {
                    value = v;
                    values.add(v);
                  }),
                ),
                const TextField(key: Key('other')),
              ],
            ),
          ),
        ),
      ),
    );
    return values;
  }

  testWidgets('on tape directement 2000 morceaux sur 20 000', (tester) async {
    final values = await pump(tester);
    expect(find.text('Tapez un nombre entre 1 et 20000'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '2000');
    await tester.pump();

    expect(values.last, 2000);
    expect(find.text('2000'), findsOneWidget);
  });

  testWidgets('au-delà du disponible, la valeur revient au maximum', (
    tester,
  ) async {
    final values = await pump(tester, max: 300);

    await tester.enterText(find.byType(TextField).first, '5000');
    await tester.pump();

    expect(values.last, 300);
    expect(find.text('300'), findsOneWidget);
    expect(find.text('Seulement 300 morceaux disponibles'), findsOneWidget);
  });

  testWidgets('champ vide ou 0 : retour au minimum en quittant le champ', (
    tester,
  ) async {
    final values = await pump(tester);

    await tester.enterText(find.byType(TextField).first, '0');
    await tester.pump();
    expect(values, isEmpty);

    await tester.tap(find.byKey(const Key('other')));
    await tester.pump();

    expect(values.last, 1);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('les boutons - / + ajustent toujours de un', (tester) async {
    final values = await pump(tester);

    await tester.enterText(find.byType(TextField).first, '2000');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump();
    expect(values.last, 2001);

    await tester.tap(find.byIcon(Icons.remove_rounded));
    await tester.tap(find.byIcon(Icons.remove_rounded));
    await tester.pump();
    expect(values.last, 1999);
  });
}
