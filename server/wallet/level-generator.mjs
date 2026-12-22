// Canonical v2 mirror. Arithmetic stays within Number's exact integer range.
export const maxLevel = 2147483647;
const intro = [
  [6,12,90],[6,11,85],[8,14,100],[8,13,95],[8,16,120],
  [8,16,115],[8,15,110],[8,16,115],[8,16,120],[8,18,130],
  [10,20,135],[8,15,100],[10,17,115],[8,15,110],[12,21,140],
  [8,16,115],[10,18,115],[10,16,105],[8,16,120],[12,23,150],
];
const bands = [[10,6,8,8,8],[20,8,10,12,12],[50,8,10,12,14],[75,10,12,14,16],
  [100,12,14,16,18],[150,14,16,18,20],[250,16,20,20,24],[maxLevel,8,24,20,24]];
const bosses = [
  ['vault_mimic_i','Vault Mimic I',2,4],['runic_sentinel','Runic Sentinel',4,3],
  ['cobalt_mimic_ii','Cobalt Mimic II',3,3],['obsidian_warden','Obsidian Warden',4,3],
];
function stream(seed) {
  let state = seed % 2147483646 + 1;
  return bound => {
    const limit = 2147483646 - 2147483646 % bound;
    do { state = state * 48271 % maxLevel; } while (state - 1 >= limit);
    return (state - 1) % bound;
  };
}

export function generateLevel(id) {
  if (!Number.isInteger(id) || id < 1 || id > maxLevel) return null;
  const canonicalSeed = id === 1 ? 41 : stream(id + 1000003)(2147483646);
  const random = stream(canonicalSeed + 2077);
  const band = bands.find(b => id <= b[0]);
  const row = intro[id-1];
  const isBoss = id % 5 === 0;
  const [low, high] = band.slice(isBoss ? 3 : 1);
  const easy = [1,2,4,6,9].includes(id % 10);
  const count = row?.[0] ?? (id%5 === 1 ? low : id === 105 ? 20 : low + 2*random(1+(high-low)/2));
  const cols = count === 6 ? 3 : count <= 16 ? 4 : count <= 20 ? 5 : 6;
  const rows = Math.ceil(count/cols);
  const pairs = count/2;
  const [bossId, name, swapSlots, interval] = isBoss ? bosses[(id/5-1)%4] : [null];
  const mechanic = id <= 10 ? id : id <= 20 ? ({12:6,13:8,14:9,17:6,18:8,19:9})[id]
    : isBoss || id%5 === 1 ? null : 6+random(4);
  const modifiers = {};
  const tremor = mechanic === 9 && pairs%2 === 0;
  if (mechanic === 6) {
    modifiers[1] = 'chained';
    if (count >= 8 && count !== 10) modifiers[cols+2] = 'chained';
    if (id>50 && !easy) modifiers[count-1] = 'frost';
  } else if (mechanic === 7) {
    modifiers[0] = modifiers[count-1] = 'golden';
  } else if (mechanic === 8 || (mechanic === 9 && !tremor)) {
    modifiers[random(pairs)] = modifiers[pairs+random(pairs)] = 'frost';
  }
  return { rules:2, levelId:id, chapter:Math.ceil(id/10), rows, cols, canonicalSeed,
    ...(count !== rows*cols && {activeSlots:count}),
    moves:row?.[1] ?? count + (easy ? 6 : isBoss ? 4 : id%20 === 8 ? 1 : 3),
    timerSec:row?.[2] ?? pairs*9 + (easy ? 65 : isBoss ? 55 : 40),
    peekSec:id<=3 ? 5 : id<=10 ? 4 : easy ? 3.5 : 2.5,
    targetScore2Star:null, targetScore3Star:null, isBoss, bossId,
    boss:isBoss ? {id:bossId,name,swapSlots,swapEveryMoves:id===5 ? 3 : interval,telegraphMs:1500} : null,
    ...(tremor && {tremor}), modifiers };
}
