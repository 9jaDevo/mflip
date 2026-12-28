import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import 'features/challenge/browser_game.dart';
import 'features/challenge/challenge.dart';

void main() {
  WebChallenge? challenge;
  try {
    final data = web.document
        .querySelector('meta[name="mflip-challenge"]')
        ?.getAttribute('content');
    if (data != null &&
        RegExp(
          r'^/(?:c/[A-Za-z0-9_-]{32}|r/(?:[A-Za-z0-9_-]{32}|[A-HJ-NP-Za-hj-np-z2-9]{6})/play)$',
        ).hasMatch(Uri.base.path)) {
      challenge = WebChallenge.fromJson(
        jsonDecode(data) as Map<String, dynamic>,
      );
    }
  } on Object {
    challenge = null;
  }
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xff160f19),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xff77ecd1),
            foregroundColor: const Color(0xff102720),
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 18),
          ),
        ),
      ),
      home: challenge == null
          ? const Scaffold(
              body: Center(child: Text('Challenge expired or unavailable.')),
            )
          : BrowserGame(
              challenge,
              onReady: () => web.window.performance.mark('mflip-playable'),
            ),
    ),
  );
}
