import 'dart:async';

import 'package:flutter/material.dart';

/// Rebuilds every second with the time left until [target].
class Countdown extends StatefulWidget {
  const Countdown({super.key, required this.target, required this.builder, this.onDone});
  final DateTime target;
  final Widget Function(BuildContext context, Duration left) builder;
  final VoidCallback? onDone;

  @override
  State<Countdown> createState() => _CountdownState();

  /// "2d 4h 10m", "4h 10m 05s", "09:59".
  static String format(Duration d, {bool compact = false}) {
    if (d <= Duration.zero) return compact ? '00:00' : '0m';
    final days = d.inDays, h = d.inHours % 24, m = d.inMinutes % 60, s = d.inSeconds % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    if (compact) return d.inHours > 0 ? '${d.inHours}:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
    if (days > 0) return '${days}d ${h}h ${m}m';
    if (h > 0) return '${h}h ${m}m ${two(s)}s';
    return '${m}m ${two(s)}s';
  }
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;
  bool _fired = false;

  Duration get _left {
    final l = widget.target.difference(DateTime.now());
    return l.isNegative ? Duration.zero : l;
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (_left == Duration.zero && !_fired) {
        _fired = true;
        widget.onDone?.call();
      }
    });
  }

  @override
  void didUpdateWidget(Countdown old) {
    super.didUpdateWidget(old);
    if (old.target != widget.target) _fired = false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _left);
}
