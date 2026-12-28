import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/card_export.dart'
    if (dart.library.js_interop) 'export_web.dart';
import '../profile/vault_art.dart';
import 'share_card.dart';

class CardPreview extends StatefulWidget {
  const CardPreview({
    super.key,
    required this.card,
    this.valid,
    this.handoff,
    this.generated,
  });
  final ShareCard card;
  final bool Function()? valid;
  final Future<void> Function()? handoff;
  final VoidCallback? generated;
  @override
  State<CardPreview> createState() => _PreviewState();
}

class _PreviewState extends State<CardPreview> {
  Uint8List? bytes;
  String? status;
  bool square = false, busy = false, expired = false;
  Timer? timer;
  bool get valid => widget.valid?.call() ?? true;
  @override
  void initState() {
    super.initState();
    _render();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!valid && !expired) {
        unawaited(clearCard());
        setState(() {
          _forget();
          expired = true;
        });
      }
    });
  }

  void _forget() {
    final image = bytes;
    bytes = null;
    if (image != null) unawaited(MemoryImage(image).evict());
  }

  @override
  void dispose() {
    _forget();
    timer?.cancel();
    super.dispose();
  }

  Future<void> _render() async {
    if (busy || !valid) return;
    setState(() {
      busy = true;
      status = null;
      _forget();
    });
    try {
      final output = await renderCard(widget.card, square: square);
      if (!mounted || !valid) return;
      bytes = output;
      widget.generated?.call();
    } on Object {
      status = 'Could not create this card.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _act(String action) async {
    final png = bytes;
    if (busy || !valid || png == null) return;
    setState(() {
      busy = true;
      status = null;
    });
    try {
      if (action == 'link' || action == 'caption') {
        await Clipboard.setData(
          ClipboardData(
            text: action == 'link' ? widget.card.url! : widget.card.caption,
          ),
        );
        status = action == 'link' ? 'Link copied' : 'Caption copied';
      } else {
        final outcome = await exportCard(
          png,
          widget.card.caption,
          save: action == 'save',
        );
        if (!mounted || !valid) return;
        status = switch (outcome) {
          'handoff' => 'Handed to the selected app',
          'completed' => 'Action completed',
          'download' => 'Download requested',
          'saved' => 'PNG saved to the selected location',
          'cancelled' => 'Cancelled or handoff unconfirmed',
          'unavailable' => 'Unavailable here. You can still copy the caption.',
          _ => 'Export failed. Try again.',
        };
        if (action == 'share' && outcome == 'handoff') {
          try {
            await widget.handoff?.call();
          } on Object {
            status = 'Shared. Progress could not be saved.';
          }
        }
      }
    } on Object {
      status = 'Action unavailable. Try copying the caption.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = !busy && valid && bytes != null;
    return Scaffold(
      backgroundColor: night,
      appBar: AppBar(
        backgroundColor: night,
        foregroundColor: sun,
        title: const Text(
          'Share card',
          style: TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                children: [
                  if (expired || !valid)
                    const Text('This card is no longer available.')
                  else ...[
                    SizedBox(
                      height: (MediaQuery.sizeOf(context).height * .49).clamp(
                        220,
                        680,
                      ),
                      child: bytes == null
                          ? Center(
                              child: busy
                                  ? const CircularProgressIndicator(color: jade)
                                  : TextButton(
                                      onPressed: _render,
                                      child: const Text('Retry'),
                                    ),
                            )
                          : Image.memory(
                              bytes!,
                              fit: BoxFit.contain,
                              excludeFromSemantics: true,
                            ),
                    ),
                    Wrap(
                      spacing: 10,
                      children: [
                        for (final mode in [false, true])
                          ChoiceChip(
                            selected: square == mode,
                            label: Text(mode ? 'Square' : 'Portrait'),
                            selectedColor: sun,
                            labelStyle: TextStyle(
                              color: square == mode ? night : jade,
                            ),
                            onSelected: busy
                                ? null
                                : (_) {
                                    if (square != mode) {
                                      square = mode;
                                      _render();
                                    }
                                  },
                          ),
                      ],
                    ),
                    Text(
                      widget.card.caption,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
                    if (widget.card.url == null &&
                        (widget.card.kind == CardKind.boss ||
                            widget.card.kind == CardKind.record))
                      const Text(
                        'Image only · No browser challenge attached',
                        style: TextStyle(color: jade),
                      ),
                    if (widget.card.url != null)
                      const Text(
                        'Challenge valid for 7 days from creation. Match points only.',
                        style: TextStyle(color: jade),
                      ),
                    if (status != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          status!,
                          style: const TextStyle(color: sun),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: sun,
                            foregroundColor: night,
                          ),
                          onPressed: enabled ? () => _act('share') : null,
                          icon: const Icon(Icons.ios_share),
                          label: const Text('Share PNG'),
                        ),
                        for (final item in {
                          'caption': 'Copy caption',
                          if (widget.card.url != null) 'link': 'Copy link',
                          if (kIsWeb ||
                              defaultTargetPlatform == TargetPlatform.android)
                            'save': kIsWeb ? 'Download PNG' : 'Save PNG',
                        }.entries)
                          TextButton(
                            style: TextButton.styleFrom(foregroundColor: jade),
                            onPressed: enabled ? () => _act(item.key) : null,
                            child: Text(item.value),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
