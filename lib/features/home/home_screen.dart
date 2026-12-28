import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../engine/progression/session_progress.dart';
import '../../game/themes/stage_theme.dart';
import '../../game/vfx/crypt_effects.dart';

const _gold = Color(0xffffdc90),
    _mint = Color(0xff66edd5),
    _ink = Color(0xff150e21);
const _display = TextStyle(
  fontFamily: 'serif',
  fontWeight: FontWeight.bold,
  color: _gold,
);

class VaultNavigation extends StatelessWidget {
  const VaultNavigation({
    super.key,
    required this.index,
    required this.select,
    required this.child,
  });
  final int index;
  final ValueChanged<int> select;
  final Widget child;
  static const destinations = [
    (Icons.home_rounded, 'Home'),
    (Icons.map_outlined, 'Saga Map'),
    (Icons.emoji_events_outlined, 'Events'),
    (Icons.person_outline, 'Profile'),
  ];
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).aspectRatio > 1.3;
    return Material(
      color: _ink,
      child: SafeArea(
        child: Flex(
          direction: wide ? Axis.horizontal : Axis.vertical,
          children: [
            if (!wide) Expanded(child: child),
            Container(
              color: const Color(0xff24162f),
              child: Flex(
                direction: wide ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (i, item) in destinations.indexed)
                    Flexible(
                      fit: wide ? FlexFit.loose : FlexFit.tight,
                      child: Semantics(
                        selected: i == index,
                        button: true,
                        child: InkWell(
                          onTap: () => select(i),
                          child: Container(
                            width: wide ? 102 : null,
                            height: wide ? 86 : 66,
                            decoration: BoxDecoration(
                              color: i == index
                                  ? const Color(0xff173638)
                                  : null,
                              border: Border(
                                top: BorderSide(
                                  width: 2,
                                  color: i == index
                                      ? _mint
                                      : Colors.transparent,
                                ),
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  item.$1,
                                  color: i == index ? _mint : _gold,
                                ),
                                FittedBox(
                                  child: Text(
                                    item.$2,
                                    style: TextStyle(
                                      color: i == index ? _mint : _gold,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (wide) Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class VaultHome extends StatefulWidget {
  const VaultHome({
    super.key,
    required this.progress,
    required this.level,
    required this.resume,
    required this.status,
    required this.play,
    this.options,
    required this.settings,
    required this.shop,
    required this.invite,
    required this.events,
    required this.daily,
  });
  final SessionProgress progress;
  final int level;
  final bool resume, daily;
  final Widget status;
  final VoidCallback? play, options;
  final VoidCallback settings, shop, invite;
  final ValueChanged<int> events;
  @override
  State<VaultHome> createState() => _VaultHomeState();
}

class _VaultHomeState extends State<VaultHome> {
  ui.Image? room;
  StageTheme? theme;
  @override
  void dispose() {
    room?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chapter = (widget.level - 1) ~/ 10 + 1;
    final stage = StageTheme.forChapter(chapter);
    if (stage != theme) {
      room?.dispose();
      theme = stage;
      room = paintCrypt(680, 420, stage);
    }
    final title = switch (chapter) {
      3 => 'Obsidian Foundry',
      4 => 'Astral Treasury',
      _ => stage.title,
    };
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 760;
        final height = wide
            ? (box.maxHeight * .56).clamp(320.0, 540.0)
            : (box.maxHeight * .44).clamp(260.0, 400.0);
        final hero = Container(
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xffb18046), width: 1.6),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              RawImage(image: room, fit: BoxFit.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x99100820),
                      Color(0x18100820),
                      Color(0xf5100820),
                    ],
                    stops: [0, .47, .86],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      widget.daily ? 'DAILY VAULT' : 'CHAPTER $chapter',
                      style: const TextStyle(
                        color: _gold,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 3,
                      ),
                    ),
                    if (!widget.daily)
                      FittedBox(
                        child: Text(
                          title,
                          style: _display.copyWith(fontSize: wide ? 34 : 26),
                        ),
                      ),
                    Expanded(
                      child: Image.asset(
                        'assets/images/vault.png',
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                    if (!widget.daily)
                      FittedBox(
                        child: Text(
                          'Level ${widget.level}',
                          style: _display.copyWith(fontSize: wide ? 38 : 26),
                        ),
                      ),
                    const SizedBox(height: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 352),
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _mint,
                          foregroundColor: _ink,
                          minimumSize: const Size(double.infinity, 52),
                          textStyle: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        onPressed: widget.play,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(
                          widget.resume ? 'Resume Game' : 'Continue Playing',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!widget.resume)
                Positioned(
                  top: 2,
                  right: 2,
                  child: IconButton(
                    tooltip: 'Run options',
                    onPressed: widget.options,
                    icon: const Icon(Icons.tune, color: _gold),
                  ),
                ),
            ],
          ),
        );
        final tiles = [
          (Icons.diamond_outlined, 'Daily Vault', () => widget.events(2)),
          (Icons.emoji_events_rounded, 'Leagues', () => widget.events(3)),
          (Icons.group_add_rounded, 'Invite & Earn', widget.invite),
          (Icons.storefront_rounded, 'Vault Shop', widget.shop),
        ];
        final shortcuts = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            widget.status,
            for (int row = 0; row < 2; row++)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  spacing: 12,
                  children: [
                    for (final t in tiles.skip(row * 2).take(2))
                      Expanded(
                        child: Material(
                          color: const Color(0xff30203c),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: const BorderSide(color: Color(0xff765036)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: t.$3,
                            child: SizedBox(
                              height: wide ? 120 : 83,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    t.$1,
                                    color: row == 0 ? _mint : _gold,
                                    size: wide ? 38 : 29,
                                  ),
                                  const SizedBox(height: 6),
                                  FittedBox(
                                    child: Text(
                                      t.$2,
                                      style: _display.copyWith(
                                        fontSize: wide ? 21 : 17,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
        return DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              radius: .9,
              colors: [Color(0xff351740), _ink],
            ),
          ),
          child: SingleChildScrollView(
            child: Center(
              child: Container(
                constraints: BoxConstraints(
                  maxWidth: wide ? 1280 : 560,
                  minHeight: box.maxHeight,
                ),
                padding: EdgeInsets.all(wide ? 28 : 14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              child: Text.rich(
                                TextSpan(
                                  style: _display.copyWith(
                                    fontSize: wide ? 50 : 35,
                                  ),
                                  children: const [
                                    TextSpan(
                                      text: 'm',
                                      style: TextStyle(color: _mint),
                                    ),
                                    TextSpan(text: 'Flip'),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Flexible(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: FittedBox(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.monetization_on_rounded,
                                    color: _gold,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    '${widget.progress.coins}',
                                    style: _display.copyWith(fontSize: 21),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Settings',
                          onPressed: widget.settings,
                          icon: const Icon(
                            Icons.settings_outlined,
                            color: _gold,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: wide ? 26 : 12),
                    if (wide)
                      Row(
                        spacing: 24,
                        children: [
                          Expanded(flex: 6, child: hero),
                          Expanded(flex: 5, child: shortcuts),
                        ],
                      )
                    else ...[
                      hero,
                      const SizedBox(height: 12),
                      shortcuts,
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
