import Zip from "adm-zip";
const kit = new Zip();
for (const name of [
  "mflip.svg",
  "icon.png",
  "hero.webp",
  "guardian.webp",
  "swap.webp",
  "match.webp",
  "obsidian.webp",
])
  kit.addLocalFile("public/" + name);
kit.addFile(
  "About mFlip.txt",
  Buffer.from(`mFlip is a fantasy memory puzzle game by EC Limited. Players uncover matching relics, track shifting vaults and face ancient guardians across a growing adventure.

EC Limited • FCT Abuja, Nigeria
cs@mflipgame.com
https://mflipgame.com

Media credit — mFlip / EC Limited
Use the mFlip spelling. The gold wordmark is designed for a dark background.
hero and guardian are AI-assisted promotional illustrations. Gameplay captures swap, match and obsidian show the Vault Mimic, Runic Sentinel and Obsidian Warden respectively, cropped to the play area. For editorial use. Contact EC Limited for commercial permissions.`),
);
kit.writeZip("public/mflip-press.zip");
