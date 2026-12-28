import 'dart:async';
import 'package:flutter/material.dart';

import 'seasonal_titles.dart';
import 'vault_art.dart';

/// Anchor once on receipt. Changing the device clock cannot extend a title.
class TitleClock {
  TitleClock(this.serverNow) : _watch = Stopwatch()..start();
  final DateTime serverNow;
  final Stopwatch _watch;
  DateTime get now => serverNow.add(_watch.elapsed);
}

class TitleFlair extends StatefulWidget {
  const TitleFlair({
    super.key,
    required this.clock,
    required this.awards,
    required this.humor,
    this.compact = false,
    this.onShare,
  });
  final ValueChanged<SeasonalAward>? onShare;
  final TitleClock clock;
  final List<SeasonalAward> awards;
  final bool humor, compact;
  @override
  State<TitleFlair> createState() => _TitleFlairState();
}

class _TitleFlairState extends State<TitleFlair> {
  Timer? timer;
  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    timer?.cancel();
    final now = widget.clock.now;
    final rows = <Widget>[];
    var next = const Duration(minutes: 1);
    for (final award in widget.awards) {
      if (!award.visibleAt(now, humor: widget.humor)) continue;
      final t = award.title;
      final left = award.expiresAtUtc.difference(now);
      if (left < next) next = left;
      final remaining = left.inDays > 0
          ? '${left.inDays}d ${left.inHours % 24}h'
          : left.inHours > 0
          ? '${left.inHours}h ${left.inMinutes % 60}m'
          : left.inMinutes > 0
          ? '${left.inMinutes}m'
          : '<1m';
      rows.add(
        Container(
          margin: const EdgeInsets.only(top: 6),
          padding: EdgeInsets.all(widget.compact ? 4 : 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: t.light.withAlpha(108)),
            gradient: LinearGradient(colors: [t.light.withAlpha(42), night]),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              VaultArt.title(t, size: widget.compact ? 27 : 47),
              const SizedBox(width: 6),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.label,
                      style: TextStyle(
                        fontSize: widget.compact ? 13 : 15,
                        fontWeight: FontWeight.bold,
                        color: t.light,
                      ),
                    ),
                    Text(
                      'Expires in $remaining',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.onShare != null)
                IconButton(
                  tooltip: 'Share title',
                  color: jade,
                  onPressed: () => widget.onShare!(award),
                  icon: const Icon(Icons.ios_share),
                ),
            ],
          ),
        ),
      );
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    timer = Timer(next, () => setState(() {}));
    return Wrap(spacing: 6, children: rows);
  }
}
