import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/widgets/confetti_overlay.dart';
import 'package:streak/core/widgets/fireworks_overlay.dart';
import 'package:streak/features/goals/goal_shade.dart';
import 'package:streak/services/check_sound.dart';

/// Once per day, however often the last goal is unchecked and checked again.
void showPerfectDay(int streak) {
  final today = AppClock.today().dayKey;
  if (LocalStore.setting('perfectDayShown', '') == today) return;
  final navigator = AppNavigator.key.currentState;
  if (navigator == null) return;
  unawaited(LocalStore.writeSetting('perfectDayShown', today));
  unawaited(navigator.push(
    PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, _, _) => PerfectDayPage(streak: streak),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  ));
}

class PerfectDayPage extends StatefulWidget {
  const PerfectDayPage({super.key, required this.streak});

  final int streak;

  @override
  State<PerfectDayPage> createState() => _PerfectDayPageState();
}

class _PerfectDayPageState extends State<PerfectDayPage> {
  int _bursts = 1;
  Timer? _timer;

  bool get _milestone => const {7, 30, 50, 100, 200, 365}.contains(widget.streak);

  @override
  void initState() {
    super.initState();
    CheckSound.play();
    HapticFeedback.heavyImpact();
    // Each burst runs 1.7 s, so let it finish before the next one.
    _timer = Timer.periodic(const Duration(milliseconds: 1800), (timer) {
      if (_bursts >= (_milestone ? 6 : 2)) return timer.cancel();
      HapticFeedback.mediumImpact();
      setState(() => _bursts++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _line => switch (widget.streak) {
        >= 100 => 'This is who you are now.',
        >= 30 => 'A month of keeping promises to yourself.',
        >= 7 => 'A full week. Quitting just got expensive.',
        >= 3 => 'Past day 2. That\'s where you used to stop.',
        2 => 'Day 2 is where most people quit. You didn\'t.',
        _ => 'Every goal done. Do it again tomorrow.',
      };

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final days = widget.streak < 1 ? 1 : widget.streak;
    return Scaffold(
      backgroundColor: const Color(0xF20B1F13),
      body: Stack(
        children: [
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: still ? 1 : 0.3, end: 1),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.elasticOut,
                      builder: (_, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: Text(
                        '$days',
                        style: TextStyle(
                          fontSize: 128,
                          height: 1,
                          fontWeight: FontWeight.w900,
                          color: goalGreens.first,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      days == 1 ? 'perfect day' : 'perfect days in a row',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _line,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, color: Colors.white70),
                    ),
                    const SizedBox(height: 40),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: goalGreens[1],
                        foregroundColor: const Color(0xFF0B1F13),
                        minimumSize: const Size(220, 54),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Keep it going'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!still)
            Positioned.fill(
              child: IgnorePointer(
                child: _milestone && _bursts.isEven
                    ? FireworksOverlay(trigger: _bursts)
                    : ConfettiOverlay(trigger: _bursts),
              ),
            ),
        ],
      ),
    );
  }
}
