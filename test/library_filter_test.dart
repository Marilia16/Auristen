import 'package:auristen/data/alphabetical.dart';
import 'package:auristen/ui/library_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('initialLetter', () {
    test('letras comuns e acentuadas viram A-Z maiúsculo', () {
      expect(initialLetter('Água'), 'A');
      expect(initialLetter('édith'), 'E');
      expect(initialLetter('çedilha'), 'C');
      expect(initialLetter('zebra'), 'Z');
    });

    test('pontuação no começo é ignorada', () {
      expect(initialLetter("(I Can't Get No) Satisfaction"), 'I');
      expect(initialLetter('¿Qué?'), 'Q');
    });

    test('números, símbolos e vazio caem em #', () {
      expect(initialLetter('99 Luftballons'), '#');
      expect(initialLetter(''), '#');
      expect(initialLetter('   '), '#');
      expect(initialLetter('!!!'), '#');
    });
  });

  group('searchKey', () {
    test('ignora caixa, acento, apóstrofo e pontuação', () {
      expect(searchKey("Don't Stop"), 'dont stop');
      expect(searchKey('DON\u2019T-STOP!!'), 'dont stop');
      expect(searchKey('  Coração  '), 'coracao');
    });
  });

  group('matchesSearch', () {
    test('busca vazia combina com tudo', () {
      expect(matchesSearch(['Qualquer coisa'], ''), isTrue);
      expect(matchesSearch(['Qualquer coisa'], '   '), isTrue);
    });

    test('ignora acentos e caixa, e aceita só um pedaço do nome', () {
      expect(matchesSearch(['Coração'], 'cora'), isTrue);
      expect(matchesSearch(['Coração'], 'CORAÇÃO'), isTrue);
      expect(matchesSearch(['Don\'t Stop Me Now'], 'dont stop'), isTrue);
    });

    test('todas as palavras precisam aparecer, em qualquer campo', () {
      const fields = ['Bohemian Rhapsody', 'Queen', 'A Night at the Opera'];
      expect(matchesSearch(fields, 'queen bohemian'), isTrue);
      expect(matchesSearch(fields, 'rhapsody night'), isTrue);
      expect(matchesSearch(fields, 'queen thriller'), isFalse);
      expect(matchesSearch(fields, 'xyz'), isFalse);
    });
  });

  group('FilterableLibrary', () {
    const names = [
      '99 Luftballons',
      'Água',
      'Bohemian Rhapsody',
      'Coração',
      "Don't Stop",
      'Édith',
    ];

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FilterableLibrary<String>(
              items: names,
              nameOf: (name) => name,
              searchFieldsOf: (name) => [name],
              searchHint: 'Buscar',
              builder: (context, visible) => ListView(
                children: [
                  for (final name in visible) ListTile(title: Text(name)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    /// Opens the letter sheet and taps [label] ("Todas", "#" or A-Z).
    Future<void> pickLetter(WidgetTester tester, String label) async {
      await tester.tap(find.byTooltip('Filtrar por letra'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, label));
      await tester.pumpAndSettle();
    }

    testWidgets('mostra tudo no começo e esconde as letras', (tester) async {
      await pump(tester);
      for (final name in names) {
        expect(find.text(name), findsOneWidget);
      }
      // As letras só aparecem depois de tocar no ícone de filtro.
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.byTooltip('Filtrar por letra'), findsOneWidget);
    });

    testWidgets('a busca reduz a lista ignorando acentos', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'cora');
      await tester.pump();
      expect(find.text('Coração'), findsOneWidget);
      expect(find.text('Água'), findsNothing);
      expect(find.text('Bohemian Rhapsody'), findsNothing);
    });

    testWidgets('o filtro por letra mostra só aquela inicial', (tester) async {
      await pump(tester);
      await pickLetter(tester, 'A');
      expect(find.text('Água'), findsOneWidget);
      expect(find.text('Bohemian Rhapsody'), findsNothing);
      // Uma etiqueta avisa que há um filtro ligado.
      expect(find.text('Letra A'), findsOneWidget);

      await pickLetter(tester, '#');
      expect(find.text('99 Luftballons'), findsOneWidget);
      expect(find.text('Água'), findsNothing);

      // "Édith" entra em E (acento ignorado).
      await pickLetter(tester, 'E');
      expect(find.text('Édith'), findsOneWidget);
    });

    testWidgets('letra sem nenhuma música fica desativada', (tester) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Filtrar por letra'));
      await tester.pumpAndSettle();
      final chip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Z'),
      );
      expect(chip.onSelected, isNull);
    });

    testWidgets('escolher a letra de novo ou "Todas" desfaz o filtro', (
      tester,
    ) async {
      await pump(tester);
      await pickLetter(tester, 'B');
      expect(find.text('Água'), findsNothing);

      await pickLetter(tester, 'B');
      expect(find.text('Água'), findsOneWidget);
      expect(find.text('Letra B'), findsNothing);

      await pickLetter(tester, 'C');
      expect(find.text('Água'), findsNothing);
      await pickLetter(tester, 'Todas');
      expect(find.text('Água'), findsOneWidget);
    });

    testWidgets('sem resultado mostra aviso e dá para limpar', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pump();
      expect(find.text('Nenhum resultado'), findsOneWidget);

      await tester.tap(find.text('Limpar filtros'));
      await tester.pump();
      expect(find.text('Nenhum resultado'), findsNothing);
      for (final name in names) {
        expect(find.text(name), findsOneWidget);
      }
    });
  });
}
