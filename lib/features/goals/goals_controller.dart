import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/goals/cloud_account.dart';
import 'package:streak/features/goals/goal_nudges.dart';
import 'package:streak/features/goals/goal_sync.dart';
import 'package:streak/features/goals/goals_state.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/services/notification_service.dart';

class GoalsController extends ChangeNotifier {
  GoalsController({required this.habits, required this.cloud});

  static const _syncEvery = Duration(hours: 6);

  static bool get enabled => LocalStore.setting('goalsSeeded', false);

  final HabitsController habits;
  final CloudAccount cloud;

  GoalsState state = GoalsState.load();
  List<Film> films = const [];
  bool syncing = false;
  List<String> problems = const [];

  AppLifecycleListener? _life;
  bool _disposed = false;

  Film? get pick => films.where((f) => f.slug == state.pick).firstOrNull;

  int get seen => state.watched.length;

  bool isWatched(Film film) => state.watched.containsKey(film.slug);

  Future<void> start() async {
    if (!enabled) return;
    _life = AppLifecycleListener(
      onResume: _wake,
      onHide: () => unawaited(cloud.autoBackup()),
    );
    final raw = await rootBundle.loadString('assets/goals/top500.json');
    films = [
      for (final map in jsonDecode(raw) as List)
        Film.fromMap(map as Map<String, dynamic>),
    ];
    if (pick == null || isWatched(pick!)) await _choose();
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

  Future<void> _wake() async {
    await GoalNudges.replan();
    final last = DateTime.fromMillisecondsSinceEpoch(state.syncedAt);
    if (DateTime.now().difference(last) >= _syncEvery) await sync();
    await cloud.autoBackup();
  }

  Future<void> _set(GoalsState next) async {
    state = next;
    notifyListeners();
    await next.save();
  }

  void reload() {
    state = GoalsState.load();
    notifyListeners();
    unawaited(GoalNudges.replan());
  }

  Future<void> _choose() async {
    final left = [
      for (final film in films)
        if (!isWatched(film) && film.slug != state.pick) film,
    ];
    final next = left.isEmpty ? null : left[Random().nextInt(left.length)];
    await _set(state.copyWith(
      pick: next?.slug ?? '',
      pickLabel: next == null ? '' : '${next.label}, ${next.length}',
    ));
  }

  Future<void> anotherPick() async {
    await _choose();
    await GoalNudges.replan();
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
    if (fresh.containsKey(state.pick)) await _choose();
    return fresh.length;
  }

  /// Returns how many Top 500 films the export added. They were watched before
  /// the challenge, so they move the starting line instead of the pace.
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
