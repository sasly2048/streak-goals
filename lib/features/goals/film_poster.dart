import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/features/goals/goal_sync.dart';
import 'package:streak/features/goals/goals_state.dart';

/// Downloads a poster once, then serves it from the cache folder.
class FilmPoster extends StatefulWidget {
  const FilmPoster({super.key, required this.film, this.radius = 10});

  final Film film;
  final double radius;

  @override
  State<FilmPoster> createState() => _FilmPosterState();
}

class _FilmPosterState extends State<FilmPoster> {
  static final Map<String, Future<File?>> _files = {};

  static final Set<_FilmPosterState> _live = {};
  static Future<void> _lookup = Future.value();

  @override
  void initState() {
    super.initState();
    _live.add(this);
  }

  @override
  void dispose() {
    _live.remove(this);
    super.dispose();
  }

  /// The plan has no poster for some films, so their page is asked for it. One
  /// at a time and only while on screen, to go easy on Letterboxd.
  static Future<String> _find(Film film) {
    final found = _lookup.then((_) async {
      if (!_live.any((poster) => poster.widget.film.slug == film.slug)) {
        throw const SyncException('Scrolled away.');
      }
      final page = await webCall(
        Uri.https('letterboxd.com', '/film/${film.slug}/'),
      );
      return parsePoster(page.body) ??
          (throw SyncException('No poster, ${page.status}.'));
    });
    _lookup = found.then((_) {}, onError: (_) {});
    return found;
  }

  static Future<File?> _load(Film film) async {
    try {
      final dir = Directory('${(await getTemporaryDirectory()).path}/posters');
      final file = File('${dir.path}/${film.slug}.jpg');
      if (file.existsSync()) return file;
      final url = film.poster.isEmpty ? await _find(film) : film.poster;
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final reply = await (await client.getUrl(Uri.parse(url))).close();
        if (reply.statusCode != 200) throw HttpException('${reply.statusCode}');
        final bytes = await reply.fold(<int>[], (all, part) => all..addAll(part));
        await dir.create(recursive: true);
        final part = File('${file.path}.part');
        await part.writeAsBytes(bytes);
        return part.rename(file.path);
      } finally {
        client.close();
      }
    } catch (_) {
      _files.remove(film.slug);
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final film = widget.film;
    final blank = Container(
      color: context.colors.surfaceContainerHighest,
      padding: const EdgeInsets.all(8),
      alignment: Alignment.center,
      child: Text(
        film.title,
        textAlign: TextAlign.center,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11, color: context.tokens.muted),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: FutureBuilder<File?>(
          future: _files[film.slug] ??= _load(film),
          builder: (_, snapshot) => snapshot.data == null
              ? blank
              : Image.file(
                  snapshot.data!,
                  fit: BoxFit.cover,
                  cacheWidth: 300,
                  semanticLabel: film.label,
                  errorBuilder: (_, _, _) => blank,
                ),
        ),
      ),
    );
  }
}
