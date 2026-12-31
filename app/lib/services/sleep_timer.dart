import 'dart:async';
import 'package:flutter/material.dart';

/// Stops playback after a set time by closing everything back to Home.
class SleepTimer {
  static final navigatorKey = GlobalKey<NavigatorState>();
  static Timer? _timer;
  static DateTime? _endsAt;

  static int get minutesLeft =>
      _endsAt == null ? 0 : (_endsAt!.difference(DateTime.now()).inSeconds / 60).ceil();

  /// 0 turns it off.
  static void set(int minutes) {
    _timer?.cancel();
    _endsAt = null;
    if (minutes <= 0) return;
    _endsAt = DateTime.now().add(Duration(minutes: minutes));
    _timer = Timer(Duration(minutes: minutes), () {
      _endsAt = null;
      navigatorKey.currentState?.popUntil((r) => r.isFirst);
    });
  }
}
