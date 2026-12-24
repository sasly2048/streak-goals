import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/widgets/app_text_field.dart';
import 'package:streak/features/goals/film_poster.dart';
import 'package:streak/features/goals/goal_shade.dart';
import 'package:streak/features/goals/goals_controller.dart';
import 'package:streak/features/goals/goals_state.dart';
import 'package:url_launcher/url_launcher.dart';

class FilmsPage extends StatefulWidget {
  const FilmsPage({super.key, this.list});

  /// Key of the list to open on, this week's films when null.
  final String? list;

  @override
  State<FilmsPage> createState() => _FilmsPageState();
}

class _FilmsPageState extends State<FilmsPage> {
  static const _week = '';
  static const _all = 'all';

  late String _scope = widget.list ?? _week;
  int _filter = 0;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final goals = context.watch<GoalsController>();
    final needle = _search.trim().toLowerCase();
    final plan = goals.plan;
    final today = AppClock.today();
    var pool = goals.films;
    String? upcoming;
    if (_scope == _week && needle.isEmpty && plan != null) {
      pool = plan.weekFilms(today, goals.state.watched);
      final next = plan.queue(today, goals.state.watched).firstOrNull;
      if (pool.isEmpty && next != null) {
        pool = plan.planned.where((f) => f.week == next.week).toList();
        final monday = DateTime.parse(next.week!);
        final from = monday.isBefore(plan.start) ? plan.start : monday;
        upcoming = 'Nothing due this week. From ${DateFormat('d MMM').format(from)}:';
      }
    } else if (_scope != _week && _scope != _all) {
      pool = pool.where((f) => f.lists.contains(_scope)).toList();
      if (_scope == 'lb500') pool.sort((a, b) => a.rank!.compareTo(b.rank!));
    }
    final films = [
      for (final film in pool)
        if ((_filter == 0 || goals.isWatched(film) == (_filter == 2)) &&
            film.label.toLowerCase().contains(needle))
          film,
    ];
    return Scaffold(
      appBar: AppBar(title: Text('Films · ${goals.seen} watched')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: AppTextField(
              hint: _scope == _week ? 'Search every film' : 'Search title or year',
              onChanged: (value) => setState(() => _search = value),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final (key, name) in [
                  (_week, 'This week'),
                  (_all, 'All films'),
                  for (final list in plan?.mainLists ?? const <FilmList>[])
                    (list.key, list.name),
                  for (final list in plan?.lists ?? const <FilmList>[])
                    if (!list.plan) (list.key, list.name),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(name),
                      showCheckmark: false,
                      selected: _scope == key,
                      onSelected: (_) => setState(() => _scope = key),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('All')),
              ButtonSegment(value: 1, label: Text('To watch')),
              ButtonSegment(value: 2, label: Text('Watched')),
            ],
            selected: {_filter},
            onSelectionChanged: (value) => setState(() => _filter = value.first),
          ),
          const SizedBox(height: 10),
          if (upcoming != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                upcoming,
                style: TextStyle(fontSize: 13, color: context.tokens.muted),
              ),
            ),
          Expanded(
            child: films.isEmpty
                ? Center(
                    child: Text(
                      'No films here.',
                      style: TextStyle(color: context.tokens.muted),
                    ),
                  )
                : GridView.builder(
                    padding: context.pagePadding(16, 4, 16, 24),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 130,
                      childAspectRatio: 2 / 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: films.length,
                    itemBuilder: (_, i) => _FilmTile(
                      film: films[i],
                      watched: goals.isWatched(films[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _FilmTile extends StatelessWidget {
  const _FilmTile({required this.film, required this.watched});

  final Film film;
  final bool watched;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '${film.label}, '
            '${film.rank == null ? '' : 'Top 500 rank ${film.rank}, '}'
            '${watched ? 'watched' : 'not watched'}',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () => showFilmSheet(context, film),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(opacity: watched ? 0.45 : 1, child: FilmPoster(film: film)),
              if (film.rank != null)
                Positioned(
                  left: 6,
                  top: 6,
                  child: _Badge('${film.rank}', Colors.black87, Colors.white),
                ),
              if (watched)
                Center(
                  child: Icon(LucideIcons.circleCheck, size: 34, color: goalGreens[1]),
                ),
            ],
          ),
        ),
      );
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.fill, this.ink);

  final String text;
  final Color fill;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          text,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ink),
        ),
      );
}

Future<void> showFilmSheet(BuildContext context, Film film) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) {
        final goals = sheet.watch<GoalsController>();
        final watched = goals.isWatched(film);
        final lists = [
          for (final list in goals.plan?.lists ?? const <FilmList>[])
            if (film.lists.contains(list.key)) list.name,
        ];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 96, child: FilmPoster(film: film)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            film.title,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            film.facts,
                            style: TextStyle(color: sheet.tokens.muted),
                          ),
                          if (lists.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Counts for ${lists.join(', ')}',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                color: sheet.tokens.muted,
                              ),
                            ),
                          ],
                          if (film.note != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              film.note!,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () {
                    Navigator.of(sheet).pop();
                    watched ? goals.unwatch(film) : goals.markWatched(film);
                  },
                  child: Text(watched ? 'Mark as not watched' : 'I watched it'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => launchUrl(
                    Uri.https('letterboxd.com', '/film/${film.slug}/'),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: const Text('Open on Letterboxd'),
                ),
              ],
            ),
          ),
        );
      },
    );
