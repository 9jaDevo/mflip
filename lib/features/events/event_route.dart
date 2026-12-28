import 'package:flutter/material.dart';

enum PromotionalEvent {
  weekendBossRush('weekend-boss-rush', 'Weekend Boss Rush'),
  grandChampionship('grand-championship', 'Grand Championship'),
  chapterLaunch('chapter-launch', 'Chapter Launch');

  const PromotionalEvent(this.slug, this.label);
  final String slug, label;

  static PromotionalEvent? parse(String? location) {
    final uri = Uri.tryParse(location ?? '');
    if (uri == null ||
        uri.scheme != 'mflip' ||
        uri.authority != 'event' ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.pathSegments.length != 1) {
      return null;
    }
    for (final event in values) {
      if (uri.path == '/${event.slug}') return event;
    }
    return null;
  }
}

Route<void> promotionalRoute(RouteSettings settings, PromotionalEvent? event) =>
    MaterialPageRoute(
      settings: settings,
      builder: (context) => Scaffold(
        appBar: AppBar(title: Text(event?.label ?? 'Event')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'This event is currently unavailable.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
