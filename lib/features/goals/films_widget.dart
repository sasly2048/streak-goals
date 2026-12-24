import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/features/goals/goals_state.dart';
import 'package:streak/services/home_widget_service.dart';

/// The home screen widget of the film plan.
class FilmsWidget {
  const FilmsWidget._();

  static const _rows = 4;

  static Future<void> sync(FilmPlan plan, GoalsState state) async {
    if (!hasHomeWidgets) return;
    try {
      final data = json.encode(payload(plan, state.watched, AppClock.today()));
      await HomeWidgetService.prepare();
      await HomeWidget.saveWidgetData<String>('films_data', data);
      await HomeWidgetService.updateProvider('FilmsWidgetProvider');
    } catch (e) {
      debugPrint('Film widget sync failed: $e');
    }
  }

  /// Counts the films of the main lists, each once however many lists it is on.
  static Map<String, Object?> payload(
    FilmPlan plan,
    Map<String, String> watched,
    DateTime today,
  ) {
    final main = {for (final list in plan.mainLists) list.key};
    final films = plan.films.where((f) => f.lists.any(main.contains)).toList();
    final seen = films.where((f) => watched.containsKey(f.slug)).toList();
    final due = plan.dueInWeekOf(today);
    final status = plan.statusOn(today, watched);
    final lists = [
      for (final list in plan.mainLists)
        (list, seen.where((f) => f.lists.contains(list.key)).length),
    ];
    return {
      'done': seen.length,
      'total': films.length,
      'status': due == 0 || today.isBefore(plan.start)
          ? status
          : '${plan.watchedInWeekOf(today, watched)} of $due this week · $status',
      'next': plan.queue(today, watched).firstOrNull?.title ?? '',
      // Finished lists make room for the ones still open.
      'lists': [
        for (final (list, done) in [
          ...lists.where((l) => l.$2 < l.$1.size),
          ...lists.where((l) => l.$2 >= l.$1.size),
        ].take(_rows))
          {'name': list.name, 'done': done, 'total': list.size},
      ],
    };
  }
}
