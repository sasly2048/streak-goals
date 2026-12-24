import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/features/goals/cloud_account.dart';
import 'package:streak/features/goals/film_poster.dart';
import 'package:streak/features/goals/films_page.dart';
import 'package:streak/features/goals/goal_nudges.dart';
import 'package:streak/features/goals/goal_shade.dart';
import 'package:streak/features/goals/goal_sync.dart';
import 'package:streak/features/goals/goals_controller.dart';
import 'package:streak/features/goals/goals_state.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/settings/settings_actions.dart';
import 'package:streak/features/statistics/widgets/year_heatmap.dart';

class GoalsPage extends StatelessWidget {
  const GoalsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final goals = context.watch<GoalsController>();
    final habits = context.watch<HabitsController>().habits;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: goals.sync,
        child: ListView(
          padding: context.pagePadding(
            16,
            MediaQuery.viewPaddingOf(context).top + 16,
            16,
            110,
          ),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Goals',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
                  ),
                ),
                if (goals.syncing)
                  const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                else
                  IconButton(
                    tooltip: 'Sync now',
                    onPressed: goals.sync,
                    icon: const Icon(LucideIcons.refreshCw, size: 20),
                  ),
              ],
            ),
            for (final problem in goals.problems)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  problem,
                  style: TextStyle(fontSize: 13, color: context.tokens.danger),
                ),
              ),
            const SizedBox(height: 12),
            _GridCard(habits: habits),
            const SizedBox(height: 12),
            _FilmCard(goals: goals),
            const SizedBox(height: 12),
            _YouTubeCard(goals: goals),
            const SizedBox(height: 12),
            const _NudgeCard(),
            const SizedBox(height: 12),
            const _CloudCard(),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.children, this.trailing});

  final String title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.colors.surfaceContainer,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      );
}

class _Bar extends StatelessWidget {
  const _Bar(this.value);

  final double value;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          value: value.clamp(0, 1),
          minHeight: 10,
          color: goalGreens[2],
          backgroundColor: context.colors.surfaceContainerHighest,
        ),
      );
}

Widget _muted(BuildContext context, String text) => Text(
      text,
      style: TextStyle(fontSize: 13, height: 1.4, color: context.tokens.muted),
    );

class _GridCard extends StatelessWidget {
  const _GridCard({required this.habits});

  final List<Habit> habits;

  @override
  Widget build(BuildContext context) {
    final daily = habits.where((h) => h.isDailyGoal).toList();
    final counts = <String, int>{};
    for (final habit in daily) {
      for (final entry in habit.completions.entries) {
        if (!habit.isDoneEntry(entry.value)) continue;
        counts[entry.key] = (counts[entry.key] ?? 0) + 1;
      }
    }
    return _Card(
      title: 'Every day you showed up',
      children: [
        YearHeatmap(
          year: AppClock.today().year,
          color: goalGreens[2],
          dailyCounts: counts,
          maxCount: daily.length,
          goals: true,
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _muted(context, 'Less  '),
            for (var level = 0; level <= 4; level++)
              Container(
                width: 12,
                height: 12,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                  color: goalShade(context, level, 4),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            _muted(context, ' More'),
          ],
        ),
      ],
    );
  }
}

class _FilmCard extends StatelessWidget {
  const _FilmCard({required this.goals});

  final GoalsController goals;

  @override
  Widget build(BuildContext context) {
    final film = goals.pick;
    final plan = goals.plan;
    if (plan == null) return const _Card(title: 'Films', children: []);
    final watched = goals.state.watched;
    final today = AppClock.today();
    final due = plan.dueInWeekOf(today);
    final done = due - plan.leftInWeekOf(today, watched);
    final planned = plan.planned.where(goals.isWatched).length;
    final seen = goals.seenByList;
    return _Card(
      title: due > 0 ? 'Films this week' : 'Films',
      trailing: due > 0
          ? Text(
              '$done of $due',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: goalGreens[1],
              ),
            )
          : null,
      children: [
        if (due > 0) ...[_Bar(done / due), const SizedBox(height: 8)],
        _muted(
          context,
          '${plan.statusOn(today, watched)} · $planned of ${plan.planned.length} planned films',
        ),
        if (film != null) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              SizedBox(
                width: 92,
                child: GestureDetector(
                  onTap: () => showFilmSheet(context, film),
                  child: FilmPoster(film: film),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _muted(context, 'Watch next'),
                    Text(
                      film.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    _muted(context, film.facts),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton(
                          onPressed: () {
                            HapticFeedback.mediumImpact();
                            goals.markWatched(film);
                          },
                          child: const Text('Watched'),
                        ),
                        TextButton(
                          onPressed: goals.anotherPick,
                          child: const Text('Another one'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        for (final list in plan.mainLists) _ListRow(list, seen[list.key] ?? 0),
        TextButton(
          onPressed: () => _allLists(context),
          child: const Text('All lists'),
        ),
        const SizedBox(height: 4),
        OutlinedButton(
          onPressed: () => AppNavigator.push(const FilmsPage(), fade: true),
          child: const Text('See the films'),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: () => _letterboxd(context),
          child: Text(
            goals.state.letterboxd.isEmpty
                ? 'Connect Letterboxd'
                : 'Letterboxd: ${goals.state.letterboxd}',
          ),
        ),
      ],
    );
  }

  Future<void> _allLists(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        builder: (sheet) {
          final plan = goals.plan!;
          final seen = goals.seenByList;
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                for (final list in [
                  ...plan.mainLists,
                  ...plan.lists.where((l) => !l.plan),
                ])
                  _ListRow(list, seen[list.key] ?? 0),
              ],
            ),
          );
        },
      );

  Future<void> _letterboxd(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(LucideIcons.rss),
                title: const Text('Sync a public profile'),
                subtitle: const Text(
                  'Finds films you log in your diary with a date. The profile must be public.',
                ),
                onTap: () async {
                  Navigator.of(sheet).pop();
                  final values = await _ask(
                    context,
                    title: 'Letterboxd username',
                    fields: const [('Username', false)],
                    initial: [goals.state.letterboxd],
                    check: (v) => RegExp(r'^\w*$').hasMatch(v.first)
                        ? null
                        : 'Letters, numbers and underscores only.',
                  );
                  if (values != null) await goals.setLetterboxd(values.first);
                },
              ),
              ListTile(
                leading: const Icon(LucideIcons.fileUp),
                title: const Text('Import an export ZIP'),
                subtitle: const Text(
                  'From letterboxd.com, Settings, Data. Adds every film marked as watched.',
                ),
                onTap: () {
                  Navigator.of(sheet).pop();
                  _import(context);
                },
              ),
            ],
          ),
        ),
      );

  Future<void> _import(BuildContext context) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
      withData: true,
    );
    final bytes = picked?.files.single.bytes;
    if (bytes == null || !context.mounted) return;
    await _guard(context, () async {
      final added = await goals.importExport(bytes);
      return '$added new films added.';
    });
  }
}

class _ListRow extends StatelessWidget {
  const _ListRow(this.list, this.seen);

  final FilmList list;
  final int seen;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => AppNavigator.push(FilmsPage(list: list.key), fade: true),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      list.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  _muted(context, '$seen of ${list.size}'),
                ],
              ),
              const SizedBox(height: 6),
              _Bar(seen / list.size),
            ],
          ),
        ),
      );
}

class _YouTubeCard extends StatelessWidget {
  const _YouTubeCard({required this.goals});

  final GoalsController goals;

  @override
  Widget build(BuildContext context) {
    final state = goals.state;
    final count = state.latestSubscribers;
    final number = NumberFormat.decimalPattern('en');
    final target = (count ?? 0) >= 1000 ? 10000 : 1000;
    final weekAgo = isoDay(AppClock.today().addDays(-7));
    final before = (state.subscribers.keys.toList()..sort())
        .where((day) => day.compareTo(weekAgo) <= 0)
        .lastOrNull;
    final gained =
        before == null || count == null ? null : count - state.subscribers[before]!;
    return _Card(
      title: 'YouTube',
      trailing: gained == null
          ? null
          : Text(
              '${gained < 0 ? '' : '+'}$gained this week',
              style: TextStyle(color: goalGreens[1], fontWeight: FontWeight.w800),
            ),
      children: [
        InkWell(
          onTap: () => _subscribers(context),
          child: Row(
            children: [
              Text(
                count == null ? 'Add your count' : number.format(count),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
              ),
              const SizedBox(width: 8),
              Icon(LucideIcons.pencil, size: 15, color: context.tokens.muted),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _Bar((count ?? 0) / target),
        const SizedBox(height: 8),
        _muted(
          context,
          target == 1000
              ? 'Next: 1,000 subscribers. Monetisation also needs 4,000 watch hours in a year, or 10 million Shorts views in 90 days.'
              : 'Next: 10,000 subscribers.',
        ),
        TextButton(
          onPressed: () async {
            final values = await _ask(
              context,
              title: 'YouTube channel',
              fields: const [('@handle or channel link', false)],
              initial: [state.youtube],
              check: (v) => v.first.isEmpty || channelPath(v.first) != null
                  ? null
                  : 'That is not a channel handle or link.',
            );
            if (values != null) await goals.setYouTube(values.first);
          },
          child: Text(
            state.youtube.isEmpty ? 'Connect channel' : 'Channel: ${state.youtube}',
          ),
        ),
      ],
    );
  }

  Future<void> _subscribers(BuildContext context) async {
    final values = await _ask(
      context,
      title: 'Subscribers today',
      fields: const [('For example 340', false)],
      initial: ['${goals.state.latestSubscribers ?? ''}'],
      check: (v) => parseCount(v.first) == null ? 'Enter a number.' : null,
    );
    if (values != null) await goals.setSubscribers(parseCount(values.first)!);
  }
}

class _NudgeCard extends StatefulWidget {
  const _NudgeCard();

  @override
  State<_NudgeCard> createState() => _NudgeCardState();
}

class _NudgeCardState extends State<_NudgeCard> {
  @override
  Widget build(BuildContext context) => _Card(
        title: 'Nudges',
        trailing: Switch(
          value: LocalStore.setting('goalNudges', true),
          onChanged: (on) async {
            await LocalStore.writeSetting('goalNudges', on);
            if (mounted) setState(() {});
            await GoalNudges.replan();
          },
        ),
        children: [
          _muted(
            context,
            'Plan at 8am, a push at 8pm, last call at 10:30pm. Films on Friday and Sunday. They stop once your day is done.',
          ),
        ],
      );
}

class _CloudCard extends StatelessWidget {
  const _CloudCard();

  @override
  Widget build(BuildContext context) {
    final cloud = context.watch<CloudAccount>();
    final at = cloud.backedUpAt;
    return _Card(
      title: 'Account',
      trailing: cloud.busy
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      children: [
        if (!cloud.isConfigured) ...[
          _muted(
            context,
            'Sign in to keep your progress safe if you change phones. It needs a free Supabase project first.',
          ),
          TextButton(
            onPressed: () => _server(context),
            child: const Text('Set up server'),
          ),
        ] else if (!cloud.isSignedIn) ...[
          _muted(context, 'Your progress is only on this phone.'),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: cloud.busy ? null : () => _sign(context, create: false),
            child: const Text('Sign in'),
          ),
          OutlinedButton(
            onPressed: cloud.busy ? null : () => _sign(context, create: true),
            child: const Text('Create account'),
          ),
          TextButton(
            onPressed: () => _server(context),
            child: const Text('Change server'),
          ),
        ] else ...[
          _muted(
            context,
            '${cloud.email}\n${at == null || !cloud.isLinked ? 'Not backed up yet' : 'Backed up ${DateFormat.MMMd().add_jm().format(at)}'}',
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: cloud.busy
                ? null
                : () => cloud.isLinked
                    ? _guard(context, () async {
                        await cloud.upload();
                        return 'Backed up.';
                      })
                    : _link(context),
            child: const Text('Back up now'),
          ),
          TextButton(
            onPressed: cloud.busy ? null : cloud.signOut,
            child: const Text('Sign out'),
          ),
        ],
      ],
    );
  }

  Future<void> _server(BuildContext context) async {
    final cloud = context.read<CloudAccount>();
    final values = await _ask(
      context,
      title: 'Supabase project',
      fields: const [('https://project.supabase.co', false), ('Public (anon) key', false)],
      initial: [cloud.url, ''],
      check: (v) => CloudAccount.validServer(v[0]) && v[1].isNotEmpty
          ? null
          : 'Enter the https project URL and its public key.',
    );
    if (values != null) await cloud.configure(values[0], values[1]);
  }

  Future<void> _sign(BuildContext context, {required bool create}) async {
    final cloud = context.read<CloudAccount>();
    final values = await _ask(
      context,
      title: create ? 'Create account' : 'Sign in',
      fields: const [('Email', false), ('Password', true)],
      initial: [cloud.email, ''],
      check: (v) => !v[0].contains('@')
          ? 'Enter your email address.'
          : v[1].length < 8
              ? 'Use at least 8 characters.'
              : null,
    );
    if (values == null || !context.mounted) return;
    var ready = true;
    final ok = await _guard(context, () async {
      if (create) {
        ready = await cloud.signUp(values[0], values[1]);
        return ready ? 'Account created.' : 'Check your email, then sign in.';
      }
      await cloud.signIn(values[0], values[1]);
      return 'Signed in.';
    });
    if (ok && ready && context.mounted) await _link(context);
  }

  /// First contact between this phone and the account: the user picks a winner.
  Future<void> _link(BuildContext context) async {
    final cloud = context.read<CloudAccount>();
    String? stored;
    final ok = await _guard(context, () async {
      stored = await cloud.download();
      return null;
    });
    if (!ok || !context.mounted) return;
    var restore = false;
    if (stored != null) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Your account already has a backup'),
          content: const Text(
            'Restoring replaces everything on this phone. Keeping this phone replaces the backup.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(false),
              child: const Text('Keep this phone'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: const Text('Restore backup'),
            ),
          ],
        ),
      );
      if (choice == null || !context.mounted) return;
      restore = choice;
    }
    await _guard(context, () async {
      if (!restore) {
        await cloud.upload();
        return 'Backed up.';
      }
      await context.read<HabitsController>().restoreRaw(stored!);
      await cloud.markLinked();
      if (context.mounted) {
        await context.read<GoalsController>().reload();
        if (!context.mounted) return 'Progress restored.';
        await SettingsActions.reloadAll(context);
      }
      return 'Progress restored.';
    });
  }
}

Future<bool> _guard(
  BuildContext context,
  Future<String?> Function() work,
) async {
  try {
    final message = await work();
    if (message != null && context.mounted) {
      AppSnackbar.success(context, message);
    }
    return true;
  } on SyncException catch (e) {
    if (context.mounted) AppSnackbar.error(context, '$e');
  } catch (e) {
    debugPrint('Goals action failed: $e');
    if (context.mounted) {
      AppSnackbar.error(context, 'That didn\'t work. Nothing was changed.');
    }
  }
  return false;
}

Future<List<String>?> _ask(
  BuildContext context, {
  required String title,
  required List<(String, bool)> fields,
  required List<String> initial,
  required String? Function(List<String>) check,
}) =>
    showDialog<List<String>>(
      context: context,
      builder: (_) => _AskDialog(title, fields, initial, check),
    );

class _AskDialog extends StatefulWidget {
  const _AskDialog(this.title, this.fields, this.initial, this.check);

  final String title;
  final List<(String, bool)> fields;
  final List<String> initial;
  final String? Function(List<String>) check;

  @override
  State<_AskDialog> createState() => _AskDialogState();
}

class _AskDialogState extends State<_AskDialog> {
  late final _inputs = [
    for (final text in widget.initial) TextEditingController(text: text),
  ];
  String? _error;

  @override
  void dispose() {
    for (final input in _inputs) {
      input.dispose();
    }
    super.dispose();
  }

  void _save() {
    final values = [
      for (final (i, input) in _inputs.indexed)
        widget.fields[i].$2 ? input.text : input.text.trim(),
    ];
    final error = widget.check(values);
    if (error != null) return setState(() => _error = error);
    Navigator.of(context).pop(values);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, (label, secret)) in widget.fields.indexed)
                TextField(
                  controller: _inputs[i],
                  autofocus: i == 0,
                  obscureText: secret,
                  autocorrect: false,
                  enableSuggestions: !secret,
                  decoration: InputDecoration(labelText: label),
                  onSubmitted: (_) {
                    if (i == widget.fields.length - 1) _save();
                  },
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error!,
                    style: TextStyle(color: context.tokens.danger),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      );
}
