import 'dart:convert';

import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';

abstract final class GoalIds {
  static const read = 'goal_read';
  static const code = 'goal_code';
  static const gym = 'goal_gym';
  static const focus = 'goal_focus';
  static const movies = 'goal_movies';
  static const youtube = 'goal_youtube';
}

/// Goal days are stored as yyyy-MM-dd so they sort as text and match RSS.
/// Habit completions use the app's own dayKey, which is dd-MM-yyyy.
String isoDay(DateTime day) =>
    '${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}';

class Film {
  const Film({
    required this.rank,
    required this.title,
    required this.year,
    required this.slug,
    required this.poster,
    required this.mins,
  });

  factory Film.fromMap(Map<String, dynamic> map) => Film(
        rank: map['rank'] as int,
        title: map['title'] as String,
        year: map['year'] as int,
        slug: map['slug'] as String,
        poster: map['poster'] as String,
        mins: map['mins'] as int,
      );

  final int rank;
  final String title;
  final int year;
  final String slug;
  final String poster;
  final int mins;

  String get length => '${mins ~/ 60}h ${mins % 60}m';

  String get label => '$title ($year)';
}

/// Everything the Goals tab remembers. One settings key, so file and cloud
/// backups carry it without extra code.
class GoalsState {
  const GoalsState({
    this.watched = const {},
    this.startedOn = '',
    this.startCount = 0,
    this.pick = '',
    this.pickLabel = '',
    this.letterboxd = '',
    this.youtube = '',
    this.subscribers = const {},
    this.syncedAt = 0,
  });

  factory GoalsState.load() {
    final raw = LocalStore.setting(_key, '');
    if (raw.isEmpty) return const GoalsState();
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return GoalsState(
      watched: Map<String, String>.from(map['watched'] as Map),
      startedOn: map['startedOn'] as String,
      startCount: map['startCount'] as int,
      pick: map['pick'] as String,
      pickLabel: map['pickLabel'] as String,
      letterboxd: map['letterboxd'] as String,
      youtube: map['youtube'] as String,
      subscribers: Map<String, int>.from(map['subscribers'] as Map),
      syncedAt: map['syncedAt'] as int,
    );
  }

  static const _key = 'goals';
  static const filmsPerWeek = 2;
  static final deadline = DateTime(2027, 12, 31);

  /// Slug to the day it was watched, empty when the day is unknown.
  final Map<String, String> watched;
  final String startedOn;
  final int startCount;
  final String pick;
  final String pickLabel;
  final String letterboxd;
  final String youtube;

  /// Day to subscriber count.
  final Map<String, int> subscribers;
  final int syncedAt;

  int? get latestSubscribers => subscribers.isEmpty
      ? null
      : subscribers[(subscribers.keys.toList()..sort()).last];

  /// Films ahead of (or behind, when negative) two a week since the start.
  int paceOn(DateTime day) {
    if (startedOn.isEmpty) return 0;
    final days = day.epochDay - DateTime.parse(startedOn).epochDay;
    return watched.length - startCount - days * filmsPerWeek ~/ 7;
  }

  int watchedInWeekOf(DateTime day) {
    final monday = day.startOfWeek(DateTime.monday);
    return watched.values.where((key) {
      if (key.isEmpty) return false;
      final on = DateTime.parse(key);
      return !on.isBefore(monday) && on.isBefore(monday.addDays(7));
    }).length;
  }

  GoalsState copyWith({
    Map<String, String>? watched,
    String? pick,
    String? pickLabel,
    String? letterboxd,
    String? youtube,
    Map<String, int>? subscribers,
    int? syncedAt,
    int? startCount,
  }) =>
      GoalsState(
        watched: watched ?? this.watched,
        startedOn: startedOn,
        startCount: startCount ?? this.startCount,
        pick: pick ?? this.pick,
        pickLabel: pickLabel ?? this.pickLabel,
        letterboxd: letterboxd ?? this.letterboxd,
        youtube: youtube ?? this.youtube,
        subscribers: subscribers ?? this.subscribers,
        syncedAt: syncedAt ?? this.syncedAt,
      );

  Future<void> save() => LocalStore.writeSetting(
        _key,
        jsonEncode({
          'watched': watched,
          'startedOn': startedOn,
          'startCount': startCount,
          'pick': pick,
          'pickLabel': pickLabel,
          'letterboxd': letterboxd,
          'youtube': youtube,
          'subscribers': subscribers,
          'syncedAt': syncedAt,
        }),
      );
}
