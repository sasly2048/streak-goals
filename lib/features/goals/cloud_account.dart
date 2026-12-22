import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/features/goals/goal_sync.dart';
import 'package:streak/services/backup_service.dart';

/// Email account on the user's own Supabase project, holding one backup row.
class CloudAccount extends ChangeNotifier {
  CloudAccount() : _saved = LocalStore.settingMap(_key);

  // Not in backupSettingKeys on purpose: tokens never leave the device.
  static const _key = 'cloudAccount';
  static const _backupEvery = Duration(minutes: 15);

  final Map<String, dynamic> _saved;
  bool busy = false;

  String _text(String key) => _saved[key] as String? ?? '';

  String get url => _text('url');
  String get email => _text('email');
  bool get isConfigured => url.isNotEmpty && _text('anonKey').isNotEmpty;
  bool get isSignedIn => _text('refresh').isNotEmpty;

  /// True once the user has chosen which copy wins. Until then nothing is
  /// uploaded, so a fresh phone can't overwrite the cloud with an empty app.
  bool get isLinked => _saved['linked'] == true;

  DateTime? get backedUpAt {
    final at = _saved['backedUpAt'] as int?;
    return at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
  }

  Future<void> _put(Map<String, Object?> values) async {
    _saved.addAll(values);
    await LocalStore.writeSetting(_key, Map<String, dynamic>.of(_saved));
    notifyListeners();
  }

  Future<T> _working<T>(Future<T> Function() work) async {
    busy = true;
    notifyListeners();
    try {
      return await work();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  static bool validServer(String url) {
    final uri = Uri.tryParse(url.trim());
    return uri != null && uri.scheme == 'https' && uri.host.contains('.');
  }

  Future<void> configure(String url, String anonKey) async {
    if (!validServer(url) || anonKey.trim().isEmpty) {
      throw const SyncException('Enter the https project URL and its public key.');
    }
    await _put({
      'url': Uri.parse(url.trim()).origin,
      'anonKey': anonKey.trim(),
      'refresh': '',
      'access': '',
      'linked': false,
    });
  }

  Uri _uri(String path) => Uri.parse('$url$path');

  Future<WebReply> _auth(String path, Map<String, String> body) => webCall(
        _uri('/auth/v1/$path'),
        method: 'POST',
        headers: {'apikey': _text('anonKey')},
        json: body,
      );

  static String _reason(WebReply reply) {
    try {
      final map = jsonDecode(reply.body) as Map;
      final text = map['msg'] ?? map['error_description'] ?? map['message'];
      if (text is String && text.isNotEmpty) return text;
    } catch (_) {}
    return 'The server answered ${reply.status}.';
  }

  Future<void> _keepSession(String body, {String? email}) async {
    final map = jsonDecode(body) as Map<String, dynamic>;
    await _put({
      'access': map['access_token'],
      'refresh': map['refresh_token'],
      if (email != null) 'email': email,
    });
  }

  /// Returns false when the address must be confirmed by email first.
  Future<bool> signUp(String email, String password) => _working(() async {
        final reply =
            await _auth('signup', {'email': email, 'password': password});
        if (reply.status >= 300) throw SyncException(_reason(reply));
        if ((jsonDecode(reply.body) as Map)['access_token'] == null) {
          return false;
        }
        await _keepSession(reply.body, email: email);
        return true;
      });

  Future<void> signIn(String email, String password) => _working(() async {
        final reply = await _auth(
          'token?grant_type=password',
          {'email': email, 'password': password},
        );
        if (reply.status != 200) throw SyncException(_reason(reply));
        await _put({'linked': false, 'backedUpAt': null});
        await _keepSession(reply.body, email: email);
      });

  Future<void> signOut() async {
    try {
      await _rest('POST', '/auth/v1/logout');
    } catch (e) {
      debugPrint('Sign out call failed: $e');
    }
    await _put({
      'access': '',
      'refresh': '',
      'linked': false,
      'backedUpAt': null,
    });
  }

  Future<WebReply> _rest(
    String method,
    String path, {
    Object? json,
    Map<String, String> headers = const {},
  }) async {
    Future<WebReply> send() => webCall(
          _uri(path),
          method: method,
          json: json,
          headers: {
            'apikey': _text('anonKey'),
            'Authorization': 'Bearer ${_text('access')}',
            ...headers,
          },
        );
    final first = await send();
    if (first.status != 401) return first;
    final renewed = await _auth(
      'token?grant_type=refresh_token',
      {'refresh_token': _text('refresh')},
    );
    if (renewed.status != 200) {
      if (renewed.status < 500) await _put({'access': '', 'refresh': ''});
      throw const SyncException('Your session ended. Sign in again.');
    }
    await _keepSession(renewed.body);
    return send();
  }

  /// The backup stored in the cloud, or null when there is none yet.
  Future<String?> download() => _working(() async {
        final reply = await _rest('GET', '/rest/v1/backups?select=data');
        if (reply.status != 200) throw SyncException(_reason(reply));
        final rows = jsonDecode(reply.body) as List;
        return rows.isEmpty ? null : jsonEncode((rows.first as Map)['data']);
      });

  Future<void> upload() => _working(() async {
        final reply = await _rest(
          'POST',
          '/rest/v1/backups?on_conflict=user_id',
          headers: {'Prefer': 'resolution=merge-duplicates,return=minimal'},
          json: {
            'data': jsonDecode(BackupService.snapshot()),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
        );
        if (reply.status >= 300) throw SyncException(_reason(reply));
        await markLinked();
      });

  Future<void> markLinked() => _put({
        'linked': true,
        'backedUpAt': DateTime.now().millisecondsSinceEpoch,
      });

  Future<void> autoBackup() async {
    if (!isSignedIn || !isLinked || busy) return;
    final last = backedUpAt;
    if (last != null && DateTime.now().difference(last) < _backupEvery) return;
    try {
      await upload();
    } catch (e) {
      debugPrint('Automatic cloud backup failed: $e');
    }
  }
}
