// Trusted job contract. No client write route is registered.
const days = new Map([
  ['vaultMaster', 7], ['speedDemon', 7], ['comboKing', 7], ['clown', 7],
  ['monthlySovereign', 30],
]);

export function seasonalTitle(id, awardedAt, { humorousTitles = true } = {}) {
  const duration = days.get(id);
  if (!duration || !Number.isSafeInteger(awardedAt) || awardedAt < 0 ||
      (id === 'clown' && !humorousTitles)) return null;
  return { id, awardedAt, expiresAt: awardedAt + duration * 86400000 };
}

export function activeTitles(awards, now) {
  if (!Array.isArray(awards)) return [];
  return awards.flatMap(award => {
    const validated = seasonalTitle(award?.id, award?.awardedAt);
    return validated && validated.expiresAt === award.expiresAt &&
      validated.awardedAt <= now && validated.expiresAt > now ? [validated] : [];
  });
}
