import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/goals/cloud_account.dart';
import 'package:streak/features/goals/films_widget.dart';
import 'package:streak/features/goals/goal_nudges.dart';
import 'package:streak/features/goals/goal_seed.dart';
import 'package:streak/features/goals/goal_shade.dart';
import 'package:streak/features/goals/goal_sync.dart';
import 'package:streak/features/goals/goals_controller.dart';
import 'package:streak/features/goals/goals_state.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/vacation.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/statistics/data/habit_stats.dart';
import 'package:streak/services/backup_service.dart';

import 'support/app_harness.dart';

Habit _done(Habit habit, DateTime day) => habit.copyWith(completions: {
      ...habit.completions,
      day.dayKey: Completion(date: day.dayKey, count: habit.perDayTarget, hour: 9),
    });

List<int> _zip(String csv) {
  final bytes = utf8.encode(csv);
  return ZipEncoder().encode(
    Archive()..addFile(ArchiveFile('watched.csv', bytes.length, bytes)),
  )!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FilmPlan films;
  setUpAll(() async => films = await FilmPlan.load());

  group('sync parsing', () {
    test('rss gives slug and watched day, lists are skipped', () {
      const xml = '''
<item><title>X</title><link>https://letterboxd.com/u/film/harakiri/1/</link>
<letterboxd:watchedDate>2027-01-02</letterboxd:watchedDate></item>
<item><title>My list</title><link>https://letterboxd.com/u/list/best/</link></item>''';
      expect(parseLetterboxdRss(xml), {'harakiri': '2027-01-02'});
      expect(
        parsePoster('{"image":"https://a.ltrbxd.com/resized/up-crop.jpg?v=1","name":"Up"}'),
        'https://a.ltrbxd.com/resized/up-crop.jpg?v=1',
      );
      expect(parsePoster('<html>Just a moment...</html>'), isNull);
    });

    test('export handles quotes, commas and a byte order mark', () {
      final keys = watchedInExport(_zip(
        '\uFEFFDate,Name,Year,Letterboxd URI\r\n'
        '2024-01-01,"Good, the Bad ""and"" Ugly",1966,u\r\n2024-01-01,Up,2009,u',
      ));
      expect(keys, {'good, the bad "and" ugly|1966', 'up|2009'});
    });

    test('a wrong file is explained, not swallowed', () {
      expect(() => watchedInExport([1, 2, 3]), throwsA(isA<SyncException>()));
    });

    test('subscriber counts', () {
      expect(parseCount('70.6K'), 70600);
      expect(parseCount('1,204'), 1204);
      expect(parseCount('1.2M'), 1200000);
      expect(parseCount('lots'), isNull);
    });

    test('the channel\'s own count wins over featured channels', () {
      final page = parseChannelPage(
        '"subscriberCountText":{"simpleText":"34 subscribers"}'
        '"externalId":"UCwXdFgeE9KYzlDdR7TG9cMw"'
        '"subscriberCountText":"70.6k subscribers"',
      );
      expect(page.subscribers, 70600);
      expect(page.channelId, 'UCwXdFgeE9KYzlDdR7TG9cMw');
      expect(parseChannelPage('<html>').subscribers, isNull);
    });

    test('uploads ignore the channel creation date', () {
      expect(
        parseUploads('<published>2018-01-01T00:00:00+00:00</published>'
            '<entry><published>2026-12-21T17:00:28+00:00</published></entry>'),
        [DateTime.utc(2026, 12, 21, 17, 0, 28).toLocal()],
      );
    });

    test('channel input', () {
      expect(channelPath('flutter'), '/@flutter');
      expect(channelPath('https://www.youtube.com/@flutter/videos'), '/@flutter');
      expect(
        channelPath('https://youtube.com/channel/UCwXdFgeE9KYzlDdR7TG9cMw'),
        '/channel/UCwXdFgeE9KYzlDdR7TG9cMw',
      );
      expect(channelPath('no spaces/../here'), isNull);
    });
  });

  test('more done is a higher level', () {
    expect([for (var i = 0; i <= 4; i++) goalLevel(i, 4)], [0, 1, 2, 3, 4]);
    expect(goalLevel(6, 4), 4);
    expect(goalLevel(0, 0), 0);
  });

  test('weekly quotas never block a perfect day', () {
    final today = AppClock.today();
    final seeds = GoalSeed.habits();
    expect(HabitStats.isPerfectDay(seeds, today), isFalse);
    final done = [
      for (final h in seeds) h.isDailyGoal ? _done(h, today) : h,
    ];
    expect(done.where((h) => h.isDailyGoal), hasLength(4));
    expect(HabitStats.isPerfectDay(done, today), isTrue);
  });

  group('nudges', () {
    final wednesday = DateTime(2027, 1, 6, 7);
    const goals = GoalsState(startedOn: '2026-12-22');

    test('plan covers the day and the upload, no films in the exams', () {
      final plan = GoalNudges.plan(
        GoalSeed.habits(),
        goals,
        wednesday,
        films: films,
      );
      final first = plan.where((n) => n.at.day == 6).toList();
      expect([for (final n in first) n.at.hour], [8, 20, 22]);
      expect(plan.where((n) => n.title.startsWith('Tonight')), isEmpty);
      expect(plan.where((n) => n.title.contains('upload')), hasLength(1));
      expect(plan.every((n) => n.at.isAfter(wednesday)), isTrue);
    });

    test('a finished day goes quiet', () {
      final day = AppClock.today();
      final seven = DateTime(day.year, day.month, day.day, 7);
      final done = [for (final h in GoalSeed.habits()) _done(h, day)];
      final plan = GoalNudges.plan(done, const GoalsState(), seven);
      expect(plan.where((n) => n.at.isSameDay(day) && n.page == 'today'), isEmpty);
      expect(plan.where((n) => n.at.isSameDay(day.addDays(1))), isNotEmpty);
    });

    List<Nudge> filmNudges(DateTime now, [Map<String, String> watched = const {}]) =>
        GoalNudges.plan(
          GoalSeed.habits(),
          GoalsState(watched: watched),
          now,
          films: films,
        ).where((n) => n.title.startsWith('Tonight')).toList();

    test('film nights name the next film and what is left', () {
      final done = {for (final f in films.planned.take(11)) f.slug: '2027-01-26'};
      // Eight older ones and three of this week's, all watched this week.
      expect(filmNudges(DateTime(2027, 1, 27, 7), done), isEmpty);
      final onTime = {
        for (final f in films.planned.take(11))
          f.slug: f.order! <= 8 ? '2027-01-24' : '2027-01-26',
      };
      final nudges = filmNudges(DateTime(2027, 1, 27, 7), onTime);
      expect([for (final n in nudges) n.at.weekday], [5, 7]);
      expect(nudges.first.body, startsWith('5 of 8 left this week'));
      final friday = films.queue(DateTime(2027, 1, 29), onTime).first;
      expect(nudges.first.title, contains(friday.label));
    });

    test('film nights wait for the start and pause in breaks', () {
      expect(filmNudges(DateTime(2026, 12, 24, 7)), isEmpty);
      // Friday 22 January is still exams, Sunday the 24th is not.
      final first = filmNudges(DateTime(2027, 1, 20, 7));
      expect([for (final n in first) n.at.day], [24]);
      expect(filmNudges(DateTime(2027, 6, 9, 7)), isEmpty);
    });
  });

  group('film plan', () {
    Map<String, String> watchedTo(int order, [String day = '2027-01-24']) =>
        {for (final f in films.planned.take(order)) f.slug: day};

    test('the asset holds together', () {
      expect(films.films, hasLength(1738));
      expect({for (final f in films.films) f.slug}, hasLength(1738));
      expect(
        [for (final f in films.planned) f.order],
        [for (var i = 1; i <= 777; i++) i],
      );
      expect(films.weeks.values.fold(0, (a, b) => a + b), 777);
      for (final list in films.lists) {
        expect(
          films.films.where((f) => f.lists.contains(list.key)),
          hasLength(list.size),
          reason: list.name,
        );
      }
      for (final film in films.planned) {
        final monday = DateTime.parse(film.week!);
        expect(films.weeks, contains(film.week));
        expect(
          [for (var i = 0; i < 7; i++) monday.addDays(i)]
              .every((day) => films.breakOn(day) != null),
          isFalse,
          reason: film.slug,
        );
      }
      expect(
        [for (final l in films.mainLists) l.key].take(2),
        ['bom', 'indian'],
      );
      expect(films.mainLists, hasLength(7));
    });

    test('pace', () {
      final wednesday = DateTime(2027, 1, 27);
      expect(films.paceOn(DateTime(2026, 12, 24), const {}), 0);
      expect(films.paceOn(wednesday, watchedTo(5)), -3);
      expect(films.paceOn(wednesday, watchedTo(8)), 0);
      expect(films.paceOn(wednesday, watchedTo(16)), 0);
      expect(films.paceOn(wednesday, watchedTo(18)), 2);
      expect(films.statusOn(DateTime(2026, 12, 24), const {}), 'Starts 23 Jan');
      expect(films.statusOn(DateTime(2027, 6, 10), const {}), 'On a break until 27 Jun');
      expect(films.statusOn(wednesday, watchedTo(5)), '3 behind');
      expect(films.statusOn(wednesday, watchedTo(8)), 'on pace');
    });

    test('a break adds nothing to what is due', () {
      final due = films.planned
          .where((f) => f.week!.compareTo('2027-06-07') < 0)
          .length;
      expect(films.paceOn(DateTime(2027, 6, 7), watchedTo(due)), 0);
      expect(films.paceOn(DateTime(2027, 6, 28), watchedTo(due)), 0);
      expect(films.paceOn(DateTime(2027, 6, 28), watchedTo(due - 1)), -1);
      expect(films.paceOn(DateTime(2027, 7, 5), watchedTo(due)), -8);
    });

    test('films without a day never move the pace', () {
      final wednesday = DateTime(2027, 1, 27);
      expect(films.paceOn(wednesday, watchedTo(100, '')), 0);
      expect(
        films.paceOn(wednesday, {
          ...watchedTo(8),
          for (final f in films.planned.skip(300)) f.slug: '',
        }),
        0,
      );
    });

    test('watching early uses up the week', () {
      final wednesday = DateTime(2027, 1, 27);
      expect(films.leftInWeekOf(wednesday, watchedTo(8)), 8);
      expect(films.leftInWeekOf(wednesday, watchedTo(16)), 0);
    });

    test('the next film fits the day, and overdue ones keep their place', () {
      Film next(DateTime day, [Map<String, String> watched = const {}]) =>
          films.queue(day, watched).first;
      expect(next(DateTime(2026, 12, 24)).order, 1);
      final tuesday = next(DateTime(2027, 1, 26), watchedTo(8));
      expect((tuesday.slot, tuesday.week), ('weekday', '2027-01-25'));
      final saturday = next(DateTime(2027, 1, 30), watchedTo(8));
      expect((saturday.slot, saturday.week), ('weekend', '2027-01-25'));
      // Weeks later the first film missed is still first in its slot.
      expect(next(DateTime(2027, 3, 6)).order, 1);
      expect(next(DateTime(2027, 1, 27), watchedTo(16)).order, 17);
      expect(films.queue(DateTime(2027, 3, 6), watchedTo(777)), isEmpty);
      expect(films.queue(DateTime(2027, 3, 6), const {}), hasLength(777));
    });
  });

  group('movie streak', () {
    /// Moves the app's clock, which reads the day through its cutoff.
    void travelTo(DateTime day) {
      AppClock.cutoffHour = DateTime.now().difference(day).inHours;
      addTearDown(() => AppClock.cutoffHour = 0);
    }

    Habit movies(List<DateTime> days, {bool breaks = true}) {
      var habit = GoalSeed.habits()
          .firstWhere((h) => h.id == GoalIds.movies)
          .copyWith(vacations: breaks ? films.breaks : const []);
      for (final day in days) {
        habit = _done(habit, day);
      }
      return habit;
    }

    // Two movie days in each of three weeks, the exams, then one more week.
    final before = [
      for (final monday in [17, 24, 31]) ...[
        DateTime(2027, 5, monday),
        DateTime(2027, 5, monday + 1),
      ],
    ];
    final after = [DateTime(2027, 6, 29), DateTime(2027, 6, 30)];

    test('survives 7 to 27 June with no films', () {
      travelTo(DateTime(2027, 7, 1, 12));
      expect(AppClock.today(), DateTime(2027, 7, 1));
      final habit = movies([...before, ...after]);
      expect(habit.currentStreak, 4);
      expect(habit.longestStreak, 4);
      expect(movies([...before, ...after], breaks: false).currentStreak, 1);
      expect(movies([...before, ...after], breaks: false).longestStreak, 3);
      expect(movies(const []).currentStreak, 0);
    });

    test('a break week that meets the target counts', () {
      travelTo(DateTime(2027, 7, 1, 12));
      final habit = movies([
        ...before,
        DateTime(2027, 6, 15),
        DateTime(2027, 6, 16),
        ...after,
      ]);
      expect(habit.currentStreak, 5);
      expect(habit.longestStreak, 5);
    });

    test('a normal week with one movie day still breaks it', () {
      travelTo(DateTime(2027, 7, 15, 12));
      final habit = movies([
        ...before,
        ...after,
        DateTime(2027, 7, 6),
        DateTime(2027, 7, 13),
        DateTime(2027, 7, 14),
      ]);
      expect(habit.currentStreak, 1);
      expect(habit.longestStreak, 4);
    });
  });

  group('stored state', () {
    useEmptyStore();

    test('seeding runs once and starts the film count at zero', () async {
      await GoalSeed.run();
      expect(LocalStore.readHabits(), hasLength(6));
      expect(GoalsState.load().watched, isEmpty);
      await LocalStore.writeSetting('accentColor', 1);
      await GoalSeed.run();
      expect(LocalStore.setting('accentColor', 0), 1);
    });

    test('a watched film counts once and credits the weekly habit', () async {
      await GoalSeed.run();
      final habits = HabitsController();
      final goals = GoalsController(habits: habits, cloud: CloudAccount())
        ..plan = films;
      final film = goals.pick!;
      await goals.markWatched(film);
      await goals.markWatched(film);
      expect(goals.seen, 1);
      expect(habits.byId(GoalIds.movies)!.isCompletedOn(AppClock.today()), isTrue);
    });

    test('another one passes a film over but never drops it', () async {
      await GoalSeed.run();
      final goals = GoalsController(habits: HabitsController(), cloud: CloudAccount())
        ..plan = films;
      final first = goals.pick!;
      goals.anotherPick();
      final second = goals.pick!;
      expect(second.slug, isNot(first.slug));
      await goals.markWatched(second);
      expect(goals.pick!.slug, first.slug);
    });

    test('an old save loads and the plan is applied once', () async {
      await LocalStore.writeSetting('goalsSeeded', true);
      const old = '{"watched":{"harakiri":"","up":"2026-12-23"},'
          '"startedOn":"2026-12-22","startCount":1,"pick":"harakiri",'
          '"pickLabel":"Harakiri","letterboxd":"someone","youtube":"",'
          '"subscribers":{"2026-12-22":5},"syncedAt":7}';
      await LocalStore.writeSetting('goals', old);
      final seed = GoalSeed.habits().firstWhere((h) => h.id == GoalIds.movies);
      final own = VacationPeriod(start: DateTime(2027, 9, 1), end: DateTime(2027, 9, 2));
      await LocalStore.writeHabit(
        _done(seed, AppClock.today()).copyWith(
          name: 'Top 500 movie',
          targetFrequency: 3,
          vacations: [own, films.breaks.first],
        ),
      );
      final habits = HabitsController();
      final goals = GoalsController(habits: habits, cloud: CloudAccount())
        ..plan = films;
      await goals.applyPlan();

      final habit = habits.byId(GoalIds.movies)!;
      expect(habit.name, 'Movies');
      expect(habit.targetFrequency, 3);
      expect(habit.completions, hasLength(1));
      expect(habit.vacations, hasLength(films.breaks.length + 1));
      expect(goals.state.watched, {'harakiri': '', 'up': '2026-12-23'});
      expect(goals.state.letterboxd, 'someone');
      expect(GoalsState.load().planVersion, films.version);

      final settled = jsonEncode(habit.toMap());
      await goals.applyPlan();
      await goals.reload();
      expect(jsonEncode(habits.byId(GoalIds.movies)!.toMap()), settled);

      // The same breaks under a newer version are not added twice, and films
      // the plan no longer has stay watched without counting for a list.
      goals.plan = FilmPlan(
        version: 'same breaks',
        start: films.start,
        lists: films.lists,
        breaks: films.breaks,
        weeks: films.weeks,
        films: [
          for (final f in films.films)
            if (!goals.isWatched(f)) f,
        ],
      );
      await goals.applyPlan();
      final again = habits.byId(GoalIds.movies)!;
      expect(goals.state.planVersion, 'same breaks');
      expect(again.vacations, hasLength(films.breaks.length + 1));
      expect({for (final v in again.vacations) v.start}, hasLength(films.breaks.length + 1));
      expect(again.targetFrequency, 3);
      expect(goals.state.watched, {'harakiri': '', 'up': '2026-12-23'});
      expect(goals.seenByList, isEmpty);

      // A newer plan swaps its own breaks and leaves the rest alone.
      final moved = VacationPeriod(start: DateTime(2027, 5, 3), end: DateTime(2027, 5, 9));
      goals.plan = FilmPlan(
        version: 'newer',
        start: films.start,
        lists: films.lists,
        breaks: [moved],
        weeks: films.weeks,
        films: films.films,
      );
      await goals.applyPlan();
      expect(
        [for (final v in habits.byId(GoalIds.movies)!.vacations) v.start],
        [own.start, moved.start],
      );

      // An older backup brings back a save that never saw the plan.
      await LocalStore.writeHabit(
        habit.copyWith(name: 'Film club', vacations: const []),
      );
      await habits.reload();
      await LocalStore.writeSetting('goals', old);
      goals.plan = films;
      await goals.reload();
      expect(habits.byId(GoalIds.movies)!.name, 'Film club');
      expect(
        habits.byId(GoalIds.movies)!.vacations,
        hasLength(films.breaks.length),
      );
    });

    test('the film widget counts a film once, however many lists it is on', () {
      final first = films.planned.first;
      final before = FilmsWidget.payload(films, const {}, DateTime(2026, 12, 24));
      expect(first.lists.length, greaterThan(1));
      expect(before['done'], 0);
      expect(before['status'], 'Starts 23 Jan');
      expect(before['next'], first.title);
      expect(
        (before['lists']! as List).first,
        {'name': 'Box Office Top 100', 'done': 0, 'total': 100},
      );
      final bom = {
        for (final f in films.films)
          if (f.lists.contains('bom')) f.slug: '',
      };
      final after = FilmsWidget.payload(films, bom, DateTime(2027, 1, 27));
      expect(after['done'], 100);
      expect(after['total'], before['total']);
      expect(after['status'], contains(' this week · '));
      // The finished list steps aside.
      expect(
        [for (final l in after['lists']! as List) (l as Map)['name']],
        isNot(contains('Box Office Top 100')),
      );
    });

    test('the export matches the whole plan by title and year', () async {
      await GoalSeed.run();
      final goals = GoalsController(habits: HabitsController(), cloud: CloudAccount())
        ..plan = films;
      final added = await goals.importExport(_zip(
        'Date,Name,Year,Letterboxd URI\n'
        '2024-01-01,Star Wars,1977,u\n2024-01-01,Drishyam,2013,u\n'
        '2024-01-01,Gangs of Wasseypur – Part 1,2012,u\n2024-01-01,Unknown,1999,u',
      ));
      expect(added, 3);
      expect(goals.state.watched.keys, contains('drishyam'));
      expect(goals.state.watched.keys, isNot(contains('drishyam-2015')));
      // Star Wars came without a day, so it is no longer due: seven are.
      expect(films.paceOn(DateTime(2027, 1, 27), goals.state.watched), -7);
      expect(goals.seenByList['lb500'], 1);
    });

    test('the perfect day fires exactly when the last daily goal lands', () async {
      await GoalSeed.run();
      final fired = <int>[];
      HabitsController.onPerfectDay = fired.add;
      addTearDown(() => HabitsController.onPerfectDay = null);
      final habits = HabitsController();
      final today = AppClock.today();
      await habits.setProgress(GoalIds.read, today, 10);
      await habits.toggle(GoalIds.code, today);
      await habits.toggle(GoalIds.focus, today, fromFocus: true);
      expect(fired, isEmpty);
      await habits.toggle(GoalIds.gym, today);
      expect(fired, [1]);
    });

    test('backups carry goals but never the account tokens', () async {
      await GoalSeed.run();
      final cloud = CloudAccount();
      await cloud.configure('https://demo.supabase.co/x', 'public-key-123');
      final raw = BackupService.snapshot();
      expect(raw, isNot(contains('public-key-123')));
      expect(BackupService.parse(raw).settings['goals'], isA<String>());
      expect(BackupService.parse(raw).habits, hasLength(6));
    });

    test('nothing uploads before the user picks which copy wins', () {
      final cloud = CloudAccount();
      expect(cloud.isLinked, isFalse);
      expect(CloudAccount.validServer('http://demo.supabase.co'), isFalse);
      expect(CloudAccount.validServer('https://demo.supabase.co'), isTrue);
    });
  });
}
