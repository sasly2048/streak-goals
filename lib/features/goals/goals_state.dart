import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/habits/data/vacation.dart';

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
    required this.title,
    required this.year,
    required this.slug,
    required this.poster,
    required this.mins,
    this.lists = const [],
    this.rank,
    this.order,
    this.week,
    this.slot,
    this.note,
  });

  factory Film.fromMap(Map<String, dynamic> map) => Film(
        title: map['title'] as String,
        year: map['year'] as int,
        slug: map['slug'] as String,
        poster: map['poster'] as String,
        mins: map['mins'] as int,
        lists: List<String>.from(map['lists'] as List),
        rank: map['rank'] as int?,
        order: map['order'] as int?,
        week: map['week'] as String?,
        slot: map['slot'] as String?,
        note: map['note'] as String?,
      );

  final String title;
  final int year;
  final String slug;

  /// Empty when there is none.
  final String poster;

  /// 0 when unknown.
  final int mins;

  /// Keys of the [FilmList]s this film counts for.
  final List<String> lists;

  /// Letterboxd Top 500 rank.
  final int? rank;

  /// Place in the plan, the Monday it is due (yyyy-MM-dd) and "weekend" or
  /// "weekday". All null for a film outside the plan.
  final int? order;
  final String? week;
  final String? slot;
  final String? note;

  String get length => '${mins ~/ 60}h ${mins % 60}m';

  String get label => '$title ($year)';

  String get facts => [
        '$year',
        if (mins > 0) length,
        if (rank != null) '#$rank',
      ].join(' · ');
}

class FilmList {
  const FilmList({
    required this.key,
    required this.name,
    required this.size,
    required this.plan,
    this.priority,
  });

  factory FilmList.fromMap(Map<String, dynamic> map) => FilmList(
        key: map['key'] as String,
        name: map['name'] as String,
        size: map['size'] as int,
        plan: map['plan'] as bool,
        priority: map['priority'] as int?,
      );

  final String key;
  final String name;
  final int size;

  /// Whether the plan finishes this list.
  final bool plan;
  final int? priority;
}

/// The dated film plan in assets/goals/film_plan.json. Its weeks always start
/// on Monday, whatever the habit's own week start is.
class FilmPlan {
  FilmPlan({
    required this.version,
    required this.start,
    required this.lists,
    required this.breaks,
    required this.weeks,
    required this.films,
  });

  factory FilmPlan.fromMap(Map<String, dynamic> map) {
    List<Map<String, dynamic>> rows(String key) =>
        List<Map<String, dynamic>>.from(map[key] as List);
    return FilmPlan(
      version: map['version'] as String,
      start: DateTime.parse(map['start'] as String),
      lists: rows('lists').map(FilmList.fromMap).toList(),
      breaks: rows('breaks').map(VacationPeriod.fromMap).toList(),
      weeks: {
        for (final week in rows('weeks'))
          week['start'] as String:
              (week['weekend'] as int) + (week['weekday'] as int),
      },
      films: rows('films').map(Film.fromMap).toList(),
    );
  }

  static Future<FilmPlan>? _loaded;

  /// Parsed once, then shared.
  static Future<FilmPlan> load() => _loaded ??= _read();

  static Future<FilmPlan> _read() async {
    try {
      final data = await rootBundle.load('assets/goals/film_plan.json');
      return FilmPlan.fromMap(
        jsonDecode(utf8.decode(Uint8List.sublistView(data)))
            as Map<String, dynamic>,
      );
    } catch (_) {
      _loaded = null;
      rethrow;
    }
  }

  final String version;
  final DateTime start;
  final List<FilmList> lists;
  final List<VacationPeriod> breaks;

  /// Monday to the number of films due that week.
  final Map<String, int> weeks;
  final List<Film> films;

  late final List<Film> planned = [
    for (final film in films)
      if (film.order != null) film,
  ]..sort((a, b) => a.order!.compareTo(b.order!));

  /// The lists the plan finishes, the ones to finish first on top.
  late final List<FilmList> mainLists = [
    ...lists.where((l) => l.plan && l.priority != null).toList()
      ..sort((a, b) => a.priority!.compareTo(b.priority!)),
    ...lists.where((l) => l.plan && l.priority == null),
  ];

  static String weekOf(DateTime day) => isoDay(day.startOfWeek(DateTime.monday));

  VacationPeriod? breakOn(DateTime day) =>
      breaks.where((b) => b.contains(day)).firstOrNull;

  /// Films ahead of the plan, or behind it when negative. A film imported
  /// without a day counts neither as done nor as due.
  int paceOn(DateTime day, Map<String, String> watched) {
    final now = weekOf(day);
    var done = 0;
    var due = 0;
    var thisWeek = 0;
    for (final film in planned) {
      final on = watched[film.slug];
      if (on == '') continue;
      if (on != null) done++;
      final when = film.week!.compareTo(now);
      if (when < 0) due++;
      if (when == 0) thisWeek++;
    }
    if (done < due) return done - due;
    return max(0, done - due - thisWeek);
  }

  int dueInWeekOf(DateTime day) => weeks[weekOf(day)] ?? 0;

  /// Planned films watched from Monday to Sunday, whichever week they were due.
  int watchedInWeekOf(DateTime day, Map<String, String> watched) {
    final week = weekOf(day);
    return planned.where((film) {
      final on = watched[film.slug] ?? '';
      return on.isNotEmpty && weekOf(DateTime.parse(on)) == week;
    }).length;
  }

  /// Films still to watch this week, 0 once everything due is watched early.
  int leftInWeekOf(DateTime day, Map<String, String> watched) {
    final week = weekOf(day);
    final open = planned
        .where((f) => f.week!.compareTo(week) <= 0 && !watched.containsKey(f.slug))
        .length;
    return max(0, min(dueInWeekOf(day) - watchedInWeekOf(day, watched), open));
  }

  /// Every planned film left, the one to watch on [day] first: what is due by
  /// now in today's slot, then the rest that is due, then what comes later.
  List<Film> queue(DateTime day, Map<String, String> watched) {
    final week = weekOf(day);
    final slot = day.weekday >= DateTime.saturday ? 'weekend' : 'weekday';
    final fits = <Film>[];
    final due = <Film>[];
    final later = <Film>[];
    for (final film in planned) {
      if (watched.containsKey(film.slug)) continue;
      if (film.week!.compareTo(week) > 0) {
        later.add(film);
      } else {
        (film.slot == slot ? fits : due).add(film);
      }
    }
    return [...fits, ...due, ...later];
  }

  /// What the week of [day] is about: its own films, older ones still open, and
  /// anything planned that was watched in it.
  List<Film> weekFilms(DateTime day, Map<String, String> watched) {
    final week = weekOf(day);
    return [
      for (final film in planned)
        if (film.week == week ||
            (film.week!.compareTo(week) < 0 && !watched.containsKey(film.slug)) ||
            ((watched[film.slug] ?? '').isNotEmpty &&
                weekOf(DateTime.parse(watched[film.slug]!)) == week))
          film,
    ];
  }

  String statusOn(DateTime day, Map<String, String> watched) {
    final date = DateFormat('d MMM');
    if (day.isBefore(start)) return 'Starts ${date.format(start)}';
    if (breakOn(day) case final pause?) {
      return 'On a break until ${date.format(pause.end!)}';
    }
    return switch (paceOn(day, watched)) {
      final pace && > 0 => '$pace ahead',
      final pace && < 0 => '${-pace} behind',
      _ => 'on pace',
    };
  }
}

/// Everything the Goals tab remembers. One settings key, so file and cloud
/// backups carry it without extra code.
class GoalsState {
  const GoalsState({
    this.watched = const {},
    this.startedOn = '',
    this.startCount = 0,
    this.letterboxd = '',
    this.youtube = '',
    this.subscribers = const {},
    this.syncedAt = 0,
    this.planVersion = '',
    this.planBreaks = const [],
  });

  factory GoalsState.load() {
    final raw = LocalStore.setting(_key, '');
    if (raw.isEmpty) return const GoalsState();
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return GoalsState(
      watched: Map<String, String>.from(map['watched'] as Map),
      startedOn: map['startedOn'] as String,
      startCount: map['startCount'] as int,
      letterboxd: map['letterboxd'] as String,
      youtube: map['youtube'] as String,
      subscribers: Map<String, int>.from(map['subscribers'] as Map),
      syncedAt: map['syncedAt'] as int,
      planVersion: map['planVersion'] as String? ?? '',
      planBreaks: List<String>.from(map['planBreaks'] as List? ?? const []),
    );
  }

  static const _key = 'goals';

  /// Slug to the day it was watched, empty when the day is unknown.
  final Map<String, String> watched;
  final String startedOn;
  final int startCount;
  final String letterboxd;
  final String youtube;

  /// Day to subscriber count.
  final Map<String, int> subscribers;
  final int syncedAt;

  /// The [FilmPlan] last applied to the movies habit, and the breaks it added
  /// there. Kept in here so that restoring an older backup applies it again.
  final String planVersion;
  final List<String> planBreaks;

  int? get latestSubscribers => subscribers.isEmpty
      ? null
      : subscribers[(subscribers.keys.toList()..sort()).last];

  GoalsState copyWith({
    Map<String, String>? watched,
    String? letterboxd,
    String? youtube,
    Map<String, int>? subscribers,
    int? syncedAt,
    int? startCount,
    String? planVersion,
    List<String>? planBreaks,
  }) =>
      GoalsState(
        watched: watched ?? this.watched,
        startedOn: startedOn,
        startCount: startCount ?? this.startCount,
        letterboxd: letterboxd ?? this.letterboxd,
        youtube: youtube ?? this.youtube,
        subscribers: subscribers ?? this.subscribers,
        syncedAt: syncedAt ?? this.syncedAt,
        planVersion: planVersion ?? this.planVersion,
        planBreaks: planBreaks ?? this.planBreaks,
      );

  Future<void> save() => LocalStore.writeSetting(
        _key,
        jsonEncode({
          'watched': watched,
          'startedOn': startedOn,
          'startCount': startCount,
          'letterboxd': letterboxd,
          'youtube': youtube,
          'subscribers': subscribers,
          'syncedAt': syncedAt,
          'planVersion': planVersion,
          'planBreaks': planBreaks,
        }),
      );
}
