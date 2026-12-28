enum BossDefinition {
  vaultMimic('vault_mimic_i', 'Vault Mimic I', 4, 2, 2),
  runicSentinel(
    'runic_sentinel',
    'Runic Sentinel',
    3,
    2,
    4,
    maxHp: 12,
    shieldBreak: true,
  ),
  cobaltMimic(
    'cobalt_mimic_ii',
    'Cobalt Mimic II',
    3,
    3,
    3,
    frostOnMismatch: true,
  ),
  // Phase 4 prepares the specified HP and swap cadence. Pressure rules are
  // undetermined and stay outside this encounter definition.
  obsidianWarden('obsidian_warden', 'Obsidian Warden', 3, 3, 4, maxHp: 12);

  const BossDefinition(
    this.id,
    this.title,
    this.interval,
    this.minTargets,
    this.maxTargets, {
    this.maxHp = 0,
    this.shieldBreak = false,
    this.frostOnMismatch = false,
  });

  final String id, title;
  final int interval, minTargets, maxTargets, maxHp;
  final bool shieldBreak, frostOnMismatch;
  static const telegraphDuration = Duration(milliseconds: 1500);
  static const swapDuration = Duration(milliseconds: 600);

  static BossDefinition? forId(String? id) =>
      values.where((boss) => boss.id == id).firstOrNull;
}
