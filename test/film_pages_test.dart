import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_theme.dart';
import 'package:streak/features/goals/cloud_account.dart';
import 'package:streak/features/goals/films_page.dart';
import 'package:streak/features/goals/goals_controller.dart';
import 'package:streak/features/goals/goals_page.dart';
import 'package:streak/features/goals/goals_state.dart';
import 'package:streak/features/habits/state/habits_controller.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  // The default test font is far wider than the app's, so rows would overflow
  // here that fit on a phone.
  setUpAll(() async {
    final loader = FontLoader(AppTheme.classicFont);
    for (final weight in ['Regular', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) {
      loader.addFont(rootBundle.load('fonts/${AppTheme.classicFont}-$weight.ttf'));
    }
    await loader.load();
  });

  late GoalsController goals;

  Future<void> show(WidgetTester tester, Widget page, {double textScale = 1}) async {
    final loaded = (await tester.runAsync(FilmPlan.load))!;
    // No posters, so nothing here touches the network.
    Film bare(Film f) => Film(
          title: f.title,
          year: f.year,
          slug: f.slug,
          poster: '',
          mins: f.mins,
          lists: f.lists,
          rank: f.rank,
          order: f.order,
          week: f.week,
          slot: f.slot,
          note: f.note,
        );
    goals = GoalsController(habits: HabitsController(), cloud: CloudAccount())
      ..plan = FilmPlan(
        version: loaded.version,
        start: loaded.start,
        lists: loaded.lists,
        breaks: loaded.breaks,
        weeks: loaded.weeks,
        films: loaded.films.map(bare).toList(),
      );
    addTearDown(goals.dispose);
    await pumpScreen(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: goals),
          ChangeNotifierProvider.value(value: goals.cloud),
        ],
        // Its own navigator, so sheets still find the providers above.
        child: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => page),
        ),
      ),
      textScale: textScale,
    );
  }

  for (final scale in [1.0, 1.4]) {
    testWidgets('the film card shows the next film and the lists at $scale',
        (tester) async {
      await show(tester, const GoalsPage(), textScale: scale);
      await tester.scrollUntilVisible(find.text('Watch next'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text(goals.pick!.title), findsWidgets);
      final first = goals.pick!;
      await tester.ensureVisible(find.text('Another one'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Another one'));
      await tester.pumpAndSettle();
      expect(goals.pick!.slug, isNot(first.slug));

      await tester.scrollUntilVisible(find.text('All lists'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Box Office Top 100'), findsOneWidget);
      expect(find.text('Horror 250'), findsNothing);
      await tester.ensureVisible(find.text('All lists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All lists'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Horror 250'), 100,
          scrollable: find.byType(Scrollable).last);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the films page filters, searches and opens a film', (tester) async {
    await show(tester, const FilmsPage());
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('No films here.'), findsNothing);

    await tester.ensureVisible(find.text('Box Office Top 100'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Box Office Top 100'));
    await tester.pumpAndSettle();
    expect(find.text('No films here.'), findsNothing);
    await tester.tap(find.text('Watched'));
    await tester.pumpAndSettle();
    expect(find.text('No films here.'), findsOneWidget);
    await tester.tap(find.text('All'));
    await tester.drag(find.text('Box Office Top 100'), const Offset(600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('This week'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'fire walk with me');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Twin Peaks: Fire Walk with Me'));
    await tester.pumpAndSettle();
    expect(find.text('Needs Twin Peaks seasons 1 and 2 first'), findsOneWidget);
    expect(find.textContaining('Counts for'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
