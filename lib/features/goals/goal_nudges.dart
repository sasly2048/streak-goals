import 'package:flutter/foundation.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/goals/goals_state.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/statistics/data/habit_stats.dart';
import 'package:streak/services/notification_service.dart';

class Nudge {
  const Nudge(this.at, this.title, this.body, {this.page = 'today'});

  final DateTime at;
  final String title;
  final String body;
  final String page;
}

class GoalNudges {
  const GoalNudges._();

  static const _horizon = 7;

  static const _morning = [
    ('Today\'s plan', 'Small day, big streak.'),
    ('Up you get', 'Future you is watching.'),
    ('New day, clean slate', 'Win the first one before lunch.'),
    ('Ready?', 'Nobody ever regretted finishing early.'),
  ];

  static const _comeback = [
    ('It\'s been quiet in here', 'Day 2 is where you usually quit. Prove it wrong.'),
    ('Your goals asked about you', 'One tiny win today and you\'re back.'),
    ('Still here. Still waiting.', 'Starting again beats starting over next year.'),
    ('These reminders don\'t seem to be working', 'One goal. Five minutes. Go.'),
  ];

  static const _guilt = [
    'You said you\'d do it. It\'s 8pm.',
    'The couch is winning.',
    'Two hours of scrolling, or this?',
    'Past you made a promise.',
  ];

  static bool _planning = false;
  static bool _stale = false;

  /// Plans the next week from what is stored, so it also works when a goal is
  /// checked from a notification or a widget while the app is closed. A call
  /// that lands during another one makes that one plan again.
  static Future<void> replan() async {
    _stale = true;
    if (_planning) return;
    _planning = true;
    try {
      while (_stale) {
        _stale = false;
        if (!LocalStore.setting('goalsSeeded', false)) return;
        FilmPlan? films;
        try {
          films = await FilmPlan.load();
        } catch (e) {
          debugPrint('No film nudges, the plan did not load: $e');
        }
        await NotificationService().scheduleNudges(
          LocalStore.setting('goalNudges', true)
              ? plan(
                  LocalStore.readHabits().values.toList(),
                  GoalsState.load(),
                  DateTime.now(),
                  films: films,
                )
              : const [],
        );
      }
    } catch (e) {
      debugPrint('Could not plan the nudges: $e');
    } finally {
      _planning = false;
    }
  }

  static List<Nudge> plan(
    List<Habit> all,
    GoalsState goals,
    DateTime now, {
    FilmPlan? films,
  }) {
    final habits = all.where((h) => h.isDailyGoal && !h.isArchived).toList();
    final today = DateTime(now.year, now.month, now.day);
    final streak = HabitStats.perfectStreakOf(habits, today).current;
    final plan = <Nudge>[];

    for (var ahead = 0; ahead < _horizon; ahead++) {
      final day = today.addDays(ahead);
      DateTime at(int hour, [int minute = 0]) =>
          DateTime(day.year, day.month, day.day, hour, minute);
      final left = [
        for (final h in habits)
          if (h.isScheduledOn(day) &&
              !h.isPausedOn(day) &&
              !(ahead == 0 && h.isCompletedOn(day)))
            h.name,
      ];
      final turn = day.epochDay;

      if (left.isNotEmpty) {
        // Every visit replans, so reaching day 2 of a plan means no visit.
        final lines = ahead >= 2 ? _comeback : _morning;
        final (title, body) = lines[turn % lines.length];
        plan
          ..add(Nudge(at(8), title, '$body\n${left.join(' · ')}'))
          ..add(Nudge(
            at(20),
            left.length == 1 ? 'Just ${left.single} left' : '${left.length} goals left',
            '${_guilt[turn % _guilt.length]}\n${left.join(' · ')}',
          ))
          ..add(Nudge(
            at(22, 30),
            ahead == 0 && streak > 0
                ? 'Your $streak-day streak ends at midnight'
                : 'Last call for today',
            '${left.join(', ')}. Ninety minutes left.',
          ));
      }

      if (films != null &&
          (day.weekday == DateTime.friday || day.weekday == DateTime.sunday) &&
          !day.isBefore(films.start) &&
          films.breakOn(day) == null) {
        final filmsLeft = films.leftInWeekOf(day, goals.watched);
        if (filmsLeft > 0) {
          final next = films.queue(day, goals.watched).first;
          plan.add(Nudge(
            at(18),
            'Tonight: ${next.label}${next.mins > 0 ? ', ${next.length}' : ''}',
            '$filmsLeft of ${films.dueInWeekOf(day)} left this week. Popcorn time.',
            page: 'goals',
          ));
        }
      }

      final upload = all
          .where((h) => h.id == GoalIds.youtube && !h.isArchived)
          .firstOrNull;
      if (day.weekday == DateTime.saturday &&
          upload != null &&
          !(ahead <= 7 - now.weekday && _doneThisWeek(upload, today))) {
        plan.add(Nudge(
          at(11),
          'No upload yet this week',
          'Your next subscriber can\'t find a video you didn\'t post.',
          page: 'goals',
        ));
      }
    }
    return plan.where((n) => n.at.isAfter(now)).toList();
  }

  static bool _doneThisWeek(Habit habit, DateTime today) {
    final monday = today.startOfWeek(DateTime.monday);
    return [
      for (var i = 0; i < 7; i++) monday.addDays(i),
    ].any(habit.isCompletedOn);
  }
}
