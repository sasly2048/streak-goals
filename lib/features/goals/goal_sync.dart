import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

class SyncException implements Exception {
  const SyncException(this.message);

  final String message;

  @override
  String toString() => message;
}

typedef WebReply = ({int status, String body});

Future<WebReply> webCall(
  Uri uri, {
  String method = 'GET',
  Map<String, String> headers = const {},
  Object? json,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    return await () async {
      final request = await client.openUrl(method, uri);
      request.headers.set(HttpHeaders.userAgentHeader, 'StreakGoals/1.0');
      headers.forEach(request.headers.set);
      if (json != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(json)));
      }
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      return (status: response.statusCode, body: body);
    }()
        .timeout(const Duration(seconds: 40));
  } on TimeoutException {
    throw const SyncException('The connection timed out.');
  } on IOException {
    throw const SyncException('No connection.');
  } finally {
    client.close(force: true);
  }
}

/// Films in a Letterboxd RSS feed as slug to watched day (yyyy-mm-dd).
Map<String, String> parseLetterboxdRss(String xml) {
  final films = <String, String>{};
  for (final item in RegExp(r'<item>([\s\S]*?)</item>').allMatches(xml)) {
    final text = item[1]!;
    final slug = RegExp(r'<link>[^<]*/film/([^/<]+)/').firstMatch(text)?[1];
    final day = RegExp(
      r'<letterboxd:watchedDate>(\d{4}-\d{2}-\d{2})<',
    ).firstMatch(text)?[1];
    if (slug != null && day != null) films[slug] = day;
  }
  return films;
}

/// The poster address in a Letterboxd film page, or null.
String? parsePoster(String html) => RegExp(
      r'"image":"(https://a\.ltrbxd\.com/[^"]+)"',
    ).firstMatch(html)?[1];

/// RFC 4180: quoted fields may hold commas, doubled quotes and newlines.
List<List<String>> parseCsv(String source) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    if (row.length > 1 || row.first.isNotEmpty) rows.add(row);
    row = [];
  }

  final text = source.replaceFirst('\uFEFF', '');
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c != '"') {
        field.write(c);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      endField();
    } else if (c == '\n') {
      endRow();
    } else if (c != '\r') {
      field.write(c);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

String filmKey(String title, Object year) => '${title.toLowerCase()}|$year';

/// Every [filmKey] in the watched.csv of a Letterboxd export ZIP.
Set<String> watchedInExport(List<int> zip) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(zip);
  } catch (_) {
    throw const SyncException('That file is not a Letterboxd export ZIP.');
  }
  final file = archive.files.where((f) => f.name == 'watched.csv').firstOrNull;
  if (file == null) {
    throw const SyncException('No watched.csv in that ZIP.');
  }
  final rows = parseCsv(utf8.decode(file.content as List<int>));
  if (rows.isEmpty) return const {};
  final name = rows.first.indexOf('Name');
  final year = rows.first.indexOf('Year');
  if (name < 0 || year < 0) {
    throw const SyncException('watched.csv has no Name and Year columns.');
  }
  return {
    for (final row in rows.skip(1))
      if (row.length > name && row.length > year) filmKey(row[name], row[year]),
  };
}

Future<Map<String, String>> fetchLetterboxd(String user) async {
  final reply = await webCall(Uri.https('letterboxd.com', '/$user/rss/'));
  if (reply.status == 404) {
    throw SyncException(
      'Letterboxd has no public profile "$user". Check the name, or make the profile public.',
    );
  }
  if (reply.status != 200) {
    throw SyncException('Letterboxd answered ${reply.status}.');
  }
  return parseLetterboxdRss(reply.body);
}

/// "70.6K" to 70600.
int? parseCount(String text) {
  final match = RegExp(r'^([\d.,]+)\s*([KMB]?)$', caseSensitive: false)
      .firstMatch(text.trim());
  if (match == null) return null;
  final value = double.tryParse(match[1]!.replaceAll(',', ''));
  if (value == null) return null;
  final scale = switch (match[2]!.toUpperCase()) {
    'K' => 1000,
    'M' => 1000000,
    'B' => 1000000000,
    _ => 1,
  };
  return (value * scale).round();
}

({String? channelId, int? subscribers}) parseChannelPage(String html) => (
      channelId: RegExp(r'"externalId":"(UC[\w-]{22})"').firstMatch(html)?[1],
      subscribers: parseCount(
        RegExp(r'"subscriberCountText":"([^" ]+) subscribers?"')
                .firstMatch(html)?[1] ??
            '',
      ),
    );

List<DateTime> parseUploads(String xml) => [
      for (final entry in RegExp(r'<entry>([\s\S]*?)</entry>').allMatches(xml))
        if (DateTime.tryParse(
          RegExp(r'<published>([^<]+)<').firstMatch(entry[1]!)?[1] ?? '',
        )
            case final at?)
          at.toLocal(),
    ];

/// Accepts @handle, handle, a channel id or a channel URL. Null when invalid.
String? channelPath(String input) {
  var text = input.trim();
  final uri = Uri.tryParse(text);
  if (uri != null && uri.host.endsWith('youtube.com')) {
    final parts = uri.pathSegments;
    if (parts.isEmpty) return null;
    text = parts.first == 'channel' && parts.length > 1 ? parts[1] : parts.first;
  }
  if (RegExp(r'^UC[\w-]{22}$').hasMatch(text)) return '/channel/$text';
  if (RegExp(r'^@?[\w.\-]{3,30}$').hasMatch(text)) {
    return '/${text.startsWith('@') ? text : '@$text'}';
  }
  return null;
}

/// [uploads] is null when the feed is down, which YouTube's often is.
Future<({int? subscribers, List<DateTime>? uploads})> fetchYouTube(
  String channel,
) async {
  final path = channelPath(channel);
  if (path == null) throw const SyncException('That is not a YouTube channel.');
  final page = await webCall(
    Uri.https('www.youtube.com', '$path/about', {'hl': 'en'}),
    headers: {'Accept-Language': 'en'},
  );
  if (page.status == 404) {
    throw SyncException('YouTube has no channel "$channel".');
  }
  if (page.status != 200) {
    throw SyncException('YouTube answered ${page.status}.');
  }
  final info = parseChannelPage(page.body);
  if (info.channelId == null) {
    throw const SyncException('Could not read that YouTube channel.');
  }
  final feed = await webCall(
    Uri.https('www.youtube.com', '/feeds/videos.xml', {
      'channel_id': info.channelId!,
    }),
  );
  return (
    subscribers: info.subscribers,
    uploads: switch (feed.status) {
      200 => parseUploads(feed.body),
      // A channel with no videos has no feed.
      404 => const <DateTime>[],
      _ => null,
    },
  );
}
