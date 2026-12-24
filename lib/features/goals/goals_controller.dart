import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/goals/cloud_account.dart';
import 'package:streak/features/goals/films_widget.dart';
import 'package:streak/features/goals/goal_nudges.dart';
import 'package:streak/features/goals/goal_seed.dart';
import 'package:streak/features/goals/goal_sync.dart';
import 'package:streak/features/goals/goals_state.dart';
import 'package:streak/features/habits/data/vacation.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/services/notification_service.dart';

class GoalsController extends ChangeNotifier {
  GoalsController({required this.habits, required this.cloud});

  static const _syncEvery = Duration(hours: 6);

  static bool get enabled => LocalStore.setting('goalsSeeded', false);

  final HabitsController habits;
  final CloudAccount cloud;

  GoalsState state = GoalsState.load();
  FilmPlan? plan;
  bool syncing = false;
  List<String> problems = const [];

  AppLifecycleListener? _life;
  bool _disposed = false;

  /// How often "Another one" was tapped, and on which day.
  int _skips = 0;
  String _skippedOn = '';

  List<Film> get films => plan?.films ?? const [];

  Film? get pick {
    final today = AppClock.today();
    final queue = plan?.queue(today, state.watched) ?? const [];
    if (queue.isEmpty) return null;
    return queue[_skippedOn == isoDay(today) ? _skips % queue.length : 0];
  }

  /// List key to the number of its films watched.
  Map<String, int> get seenByList {
    final seen = <String, int>{};
    for (final film in films) {
      if (!isWatched(film)) continue;
      for (final key in film.lists) {
        seen[key] = (seen[key] ?? 0) + 1;
      }
    }
    return seen;
  }

  int get seen => state.watched.length;

  bool isWatched(Film film) => state.watched.containsKey(film.slug);

  Future<void> start() async {
    if (!enabled) return;
    _life = AppLifecycleListener(
      onResume: _wake,
      onHide: () => unawaited(cloud.autoBackup()),
    );
    plan = await FilmPlan.load();
    await applyPlan();
    notifyListeners();
    await NotificationService().requestNotifications();
    await _wake();
  }

  @override
  void dispose() {
    _disposed = true;
    _life?.dispose();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  void _syncWidget() {
    if (plan case final plan?) unawaited(FilmsWidget.sync(plan, state));
  }

  Future<void> _wake() async {
    notifyListeners();
    _syncWidget();
    await GoalNudges.replan();
    final last = DateTime.fromMillisecondsSinceEpoch(state.syncedAt);
    if (DateTime.now().difference(last) >= _syncEvery) await sync();
    await cloud.autoBackup();
  }

  Future<void> _set(GoalsState next) async {
    state = next;
    notifyListeners();
    _syncWidget();
    await next.save();
  }

  Future<void> reload() async {
    state = GoalsState.load();
    notifyListeners();
    _syncWidget();
    await applyPlan();
    await GoalNudges.replan();
  }

  /// Puts the plan's breaks on the movies habit, once per plan version. A new
  /// version swaps the breaks an older one added, except those already over.
  Future<void> applyPlan() async {
    final plan = this.plan;
    if (plan == null || state.planVersion == plan.version) return;
    String key(VacationPeriod v) =>
        '${isoDay(v.start)}/${v.end == null ? '' : isoDay(v.end!)}';
    final habit = habits.byId(GoalIds.movies);
    if (habit != null) {
      final today = AppClock.today();
      final kept = [
        for (final v in habit.vacations)
          if (!state.planBreaks.contains(key(v)) || v.end!.isBefore(today)) v,
      ];
      final known = kept.map(key).toSet();
      final seed = GoalSeed.habits().firstWhere((h) => h.id == GoalIds.movies);
      final updated = habit.copyWith(
        name: habit.name == 'Top 500 movie' ? seed.name : null,
        description: habit.description == 'Two a week from the Letterboxd Top 500.'
            ? seed.description
            : null,
        vacations: [
          ...kept,
          for (final pause in plan.breaks)
            if (known.add(key(pause))) pause,
        ],
      );
      try {
        await habits.update(updated);
      } catch (e) {
        // The habit is stored by now. Only its reminders were not refreshed.
        debugPrint('Could not refresh the movie reminders: $e');
      }
    }
    await _set(state.copyWith(
      planVersion: plan.version,
      planBreaks: plan.breaks.map(key).toList(),
    ));
  }

  /// Shows the next film in line for the rest of the day. The one passed over
  /// keeps its place.
  void anotherPick() {
    final today = isoDay(AppClock.today());
    _skips = _skippedOn == today ? _skips + 1 : 1;
    _skippedOn = today;
    notifyListeners();
  }

  Future<void> markWatched(Film film) async {
    final today = AppClock.today();
    await _addWatched({film.slug: isoDay(today)});
    await habits.credit(GoalIds.movies, today);
    await GoalNudges.replan();
  }

  Future<void> unwatch(Film film) async {
    await _set(state.copyWith(watched: {...state.watched}..remove(film.slug)));
    await GoalNudges.replan();
  }

  Future<int> _addWatched(Map<String, String> found) async {
    final fresh = {
      for (final film in films)
        if (found.containsKey(film.slug) && !isWatched(film))
          film.slug: found[film.slug]!,
    };
    if (fresh.isEmpty) return 0;
    await _set(state.copyWith(watched: {...state.watched, ...fresh}));
    _skips = 0;
    return fresh.length;
  }

  /// Returns how many films the export added. It has no reliable watch days, so
  /// they get none, which also keeps them out of the pace.
  Future<int> importExport(List<int> zip) async {
    final keys = watchedInExport(zip);
    final added = await _addWatched({
      for (final film in films)
        if (keys.contains(filmKey(film.title, film.year))) film.slug: '',
    });
    await _set(state.copyWith(startCount: state.startCount + added));
    await GoalNudges.replan();
    return added;
  }

  Future<void> setLetterboxd(String user) async {
    await _set(state.copyWith(letterboxd: user));
    await sync();
  }

  Future<void> setYouTube(String channel) async {
    if (channel != state.youtube) {
      await _set(state.copyWith(youtube: channel, subscribers: const {}));
    }
    await sync();
  }

  Future<void> setSubscribers(int count) => _set(state.copyWith(
        subscribers: {...state.subscribers, isoDay(AppClock.today()): count},
      ));

  Future<void> sync() async {
    if (syncing) return;
    if (state.letterboxd.isEmpty && state.youtube.isEmpty) {
      problems = const [];
      notifyListeners();
      return;
    }
    syncing = true;
    notifyListeners();
    final failed = <String>[];
    Future<void> attempt(String source, Future<void> Function() work) async {
      try {
        await work();
      } on SyncException catch (e) {
        failed.add('$e');
      } catch (e) {
        debugPrint('$source sync failed: $e');
        failed.add('$source sync failed. Your old numbers are kept.');
      }
    }

    if (state.letterboxd.isNotEmpty) {
      await attempt('Letterboxd', () async {
        final found = await fetchLetterboxd(state.letterboxd);
        final fresh = {
          for (final film in films)
            if (found.containsKey(film.slug) && !isWatched(film))
              film.slug: found[film.slug]!,
        };
        await _addWatched(fresh);
        for (final day in fresh.values) {
          await habits.credit(GoalIds.movies, DateTime.parse(day));
        }
      });
    }
    if (state.youtube.isNotEmpty) {
      await attempt('YouTube', () async {
        final channel = await fetchYouTube(state.youtube);
        for (final at in channel.uploads ?? const <DateTime>[]) {
          await habits.credit(GoalIds.youtube, at);
        }
        final count = channel.subscribers;
        if (count == null) {
          throw const SyncException(
            'YouTube hides this channel\'s subscriber count. Tap it to type it in.',
          );
        }
        await setSubscribers(count);
        if (channel.uploads == null) {
          throw const SyncException(
            'YouTube\'s upload feed is down. It will be checked again next time, or tick the goal yourself.',
          );
        }
      });
    }
    problems = failed;
    syncing = false;
    if (failed.isEmpty) {
      await _set(
        state.copyWith(syncedAt: DateTime.now().millisecondsSinceEpoch),
      );
    }
    notifyListeners();
    await GoalNudges.replan();
  }
}
