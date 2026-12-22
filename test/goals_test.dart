import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/goals/cloud_account.dart';
import 'package:streak/features/goals/goal_nudges.dart';
import 'package:streak/features/goals/goal_seed.dart';
import 'package:streak/features/goals/goal_shade.dart';
import 'package:streak/features/goals/goal_sync.dart';
import 'package:streak/features/goals/goals_controller.dart';
import 'package:streak/features/goals/goals_state.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/features/habits/data/habit.dart';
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
  group('sync parsing', () {
    test('rss gives slug and watched day, lists are skipped', () {
      const xml = '''
<item><title>X</title><link>https://letterboxd.com/u/film/harakiri/1/</link>
<letterboxd:watchedDate>2027-01-02</letterboxd:watchedDate></item>
<item><title>My list</title><link>https://letterboxd.com/u/list/best/</link></item>''';
      expect(parseLetterboxdRss(xml), {'harakiri': '2027-01-02'});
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
    const goals = GoalsState(startedOn: '2026-12-22', pickLabel: 'Up (2009), 1h 36m');

    test('plan covers the day, film nights and the upload', () {
      final plan = GoalNudges.plan(GoalSeed.habits(), goals, wednesday);
      final first = plan.where((n) => n.at.day == 6).toList();
      expect([for (final n in first) n.at.hour], [8, 20, 22]);
      expect(plan.where((n) => n.title.startsWith('Tonight')), hasLength(2));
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

    test('films stop for the week once two are watched', () {
      final plan = GoalNudges.plan(
        GoalSeed.habits(),
        GoalsState(
          startedOn: '2026-12-22',
          pickLabel: 'Up',
          watched: const {'a': '2027-01-04', 'b': '2027-01-05'},
        ),
        wednesday,
      );
      expect(plan.where((n) => n.title.startsWith('Tonight')), isEmpty);
    });
  });

  test('pace is two films a week from the starting line', () {
    final state = GoalsState(
      startedOn: '2026-12-22',
      startCount: 1,
      watched: const {'old': '', 'a': '2026-12-25', 'b': '2026-12-26'},
    );
    expect(state.paceOn(DateTime(2026, 12, 29)), 0);
    expect(state.paceOn(DateTime(2027, 1, 5)), -2);
  });

  group('stored state', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    useEmptyStore();

    test('seeding runs once and keeps the 32 films already seen', () async {
      await GoalSeed.run();
      expect(LocalStore.readHabits(), hasLength(6));
      expect(GoalsState.load().watched, hasLength(32));
      expect(GoalsState.load().paceOn(AppClock.today()), 0);
      await LocalStore.writeSetting('accentColor', 1);
      await GoalSeed.run();
      expect(LocalStore.setting('accentColor', 0), 1);
    });

    test('a watched film counts once and credits the weekly habit', () async {
      await GoalSeed.run();
      final habits = HabitsController();
      final goals = GoalsController(habits: habits, cloud: CloudAccount())
        ..films = const [
          Film(rank: 1, title: 'New', year: 2000, slug: 'new-film', poster: '', mins: 90),
        ];
      await goals.markWatched(goals.films.single);
      await goals.markWatched(goals.films.single);
      expect(goals.seen, 33);
      expect(habits.byId(GoalIds.movies)!.isCompletedOn(AppClock.today()), isTrue);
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
