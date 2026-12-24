import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/goals/goals_state.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/reminder.dart';

class GoalSeed {
  const GoalSeed._();

  static const _everyDay = [1, 2, 3, 4, 5, 6, 7];

  static Reminder _at(String id, int hour, int minute, String message) =>
      Reminder(
        id: id,
        hour: hour,
        minute: minute,
        days: _everyDay,
        message: message,
      );

  static List<Habit> habits() => [
        Habit(
          id: GoalIds.read,
          name: 'Read',
          icon: 'bookOpen',
          description: 'Novels or self-help. Ten pages a day is 12 books a year.',
          color: const Color(0xFF3B82F6),
          order: 0,
          kind: HabitKind.quantitative,
          quantKind: QuantKind.reading,
          perDayTarget: 10,
          incrementAmount: 5,
          unitLabel: 'pages',
          reminders: [
            _at('read', 21, 0, 'Ten pages. Your book misses you.'),
          ],
        ),
        Habit(
          id: GoalIds.code,
          name: 'Coding practice',
          icon: 'code',
          description: 'One LeetCode or HackerRank problem.',
          color: const Color(0xFFF59E0B),
          order: 1,
          reminders: [
            _at('code', 19, 0, 'One problem. Even an easy one counts.'),
          ],
        ),
        Habit(
          id: GoalIds.gym,
          name: 'Gym',
          icon: 'dumbbell',
          color: const Color(0xFFEF4444),
          order: 2,
          reminders: [
            _at('gym', 17, 30, 'Shoes on. The hardest rep is the front door.'),
          ],
        ),
        Habit(
          id: GoalIds.focus,
          name: 'Productive time',
          icon: 'timer',
          description: 'One 25-minute focus session on something that matters.',
          color: const Color(0xFF8B5CF6),
          order: 3,
          focusOnly: true,
          focusMinutes: 25,
        ),
        Habit(
          id: GoalIds.movies,
          name: 'Movies',
          icon: 'clapperboard',
          description: 'Two movie days a week. The film plan picks what to watch.',
          color: const Color(0xFF10B981),
          order: 4,
          interval: HabitInterval.weekly,
          targetFrequency: 2,
        ),
        Habit(
          id: GoalIds.youtube,
          name: 'YouTube upload',
          icon: 'video',
          description: 'One upload a week. Next stop: monetised.',
          color: const Color(0xFFDC2626),
          order: 5,
          interval: HabitInterval.weekly,
        ),
      ];

  static Future<void> run() async {
    if (LocalStore.setting('goalsSeeded', false)) return;
    if (LocalStore.readHabits().isEmpty) {
      for (final habit in habits()) {
        await LocalStore.writeHabit(habit);
      }
      await LocalStore.writeSetting('accentColor', 0xFF30A14E);
      await LocalStore.writeSetting('planningEnabled', false);
      await LocalStore.writeSetting('checkSound', true);
    }
    final seen = List<String>.from(
      jsonDecode(await rootBundle.loadString('assets/goals/watched_seed.json'))
          as List,
    );
    await GoalsState(
      watched: {for (final slug in seen) slug: ''},
      startedOn: isoDay(AppClock.today()),
      startCount: seen.length,
    ).save();
    await LocalStore.writeSetting('goalsSeeded', true);
  }
}
