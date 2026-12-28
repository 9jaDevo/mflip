import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Alignment;
import 'package:rive/rive.dart' as rive;

/// Runtime contract for an optional custom VaultBox artboard.
final class VaultRiveSkin {
  VaultRiveSkin._(
    this._board,
    this._machine,
    this._model,
    this._visualState,
    this._relicIndex,
    this._modifierIndex,
  );

  static const assetPath = 'assets/rive/vault_box.riv';

  static Future<rive.File?> load() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      if (!manifest.listAssets().contains(assetPath)) return null;
      await rive.RiveNative.init();
      return await rive.File.asset(
        assetPath,
        riveFactory: rive.Factory.flutter,
      );
    } on Object {
      // The procedural renderer is available on every target.
      return null;
    }
  }

  static VaultRiveSkin? attach(rive.File file) {
    final board = file.artboard('VaultBox');
    if (board == null) return null;
    final machine = board.stateMachine('VaultState');
    final model = file.defaultArtboardViewModel(board)?.createDefaultInstance();
    final visualState = model?.number('visualState');
    final relicIndex = model?.number('relicIndex');
    final modifierIndex = model?.number('modifierIndex');
    if (machine == null ||
        model == null ||
        visualState == null ||
        relicIndex == null ||
        modifierIndex == null) {
      machine?.dispose();
      model?.dispose();
      board.dispose();
      return null;
    }
    machine.bindViewModelInstance(model);
    return VaultRiveSkin._(
      board,
      machine,
      model,
      visualState,
      relicIndex,
      modifierIndex,
    );
  }

  final rive.Artboard _board;
  final rive.StateMachine _machine;
  final rive.ViewModelInstance _model;
  final rive.ViewModelInstanceNumber _visualState;
  final rive.ViewModelInstanceNumber _relicIndex;
  final rive.ViewModelInstanceNumber _modifierIndex;

  void sync(int visualState, int relicIndex, int modifierIndex) {
    if (_visualState.value != visualState) {
      _visualState.value = visualState.toDouble();
    }
    if (_relicIndex.value != relicIndex) {
      _relicIndex.value = relicIndex.toDouble();
    }
    if (_modifierIndex.value != modifierIndex) {
      _modifierIndex.value = modifierIndex.toDouble();
    }
  }

  void update(double dt) {
    _machine.advanceAndApply(dt);
  }

  void render(Canvas canvas, double width, double height) {
    final renderer = rive.Renderer.make(canvas);
    canvas.save();
    try {
      renderer.align(
        rive.Fit.contain,
        Alignment.center,
        rive.AABB.fromValues(0, 0, width, height),
        _board.bounds,
        1,
      );
      _board.draw(renderer);
    } finally {
      canvas.restore();
      renderer.dispose();
    }
  }

  void dispose() {
    _machine.dispose();
    _model.dispose();
    _board.dispose();
  }
}
