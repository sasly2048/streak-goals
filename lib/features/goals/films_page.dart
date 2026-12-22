import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/widgets/app_text_field.dart';
import 'package:streak/features/goals/film_poster.dart';
import 'package:streak/features/goals/goal_shade.dart';
import 'package:streak/features/goals/goals_controller.dart';
import 'package:streak/features/goals/goals_state.dart';
import 'package:url_launcher/url_launcher.dart';

class FilmsPage extends StatefulWidget {
  const FilmsPage({super.key});

  @override
  State<FilmsPage> createState() => _FilmsPageState();
}

class _FilmsPageState extends State<FilmsPage> {
  int _filter = 0;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final goals = context.watch<GoalsController>();
    final needle = _search.trim().toLowerCase();
    final films = [
      for (final film in goals.films)
        if ((_filter == 0 || goals.isWatched(film) == (_filter == 2)) &&
            film.label.toLowerCase().contains(needle))
          film,
    ];
    return Scaffold(
      appBar: AppBar(title: Text('Top 500 · ${goals.seen} watched')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: AppTextField(
              hint: 'Search title or year',
              onChanged: (value) => setState(() => _search = value),
            ),
          ),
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
        label: '${film.label}, rank ${film.rank}, '
            '${watched ? 'watched' : 'not watched'}',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () => showFilmSheet(context, film),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(opacity: watched ? 0.45 : 1, child: FilmPoster(film: film)),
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
                            '${film.year} · ${film.length} · #${film.rank}',
                            style: TextStyle(color: sheet.tokens.muted),
                          ),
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
