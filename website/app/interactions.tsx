"use client";
import { useEffect, useState } from "react";
import { Picture } from "./ui";

export function Vault() {
  const [open, toggle] = useState(false);
  const [ready, setReady] = useState(false);
  useEffect(() => {
    setReady(true);
  }, []);
  return (
    <div className="scene">
      <div className="painting" data-open={open}>
        <Picture
          name="hero"
          priority
          alt="A golden vault with a luminous turquoise clasp floating in a temple"
        />
        {ready && (
          <>
            <div className="interior" />
            <div className="float" aria-hidden>
              <div className="lid">
                <Picture priority name="hero" />
              </div>
              <div className="chest">
                <Picture priority name="hero" />
              </div>
              <div className="jewel">
                <Picture priority name="hero" />
              </div>
              <img
                className="treasure"
                src="/crown.webp"
                alt=""
                width="220"
                height="220"
              />
            </div>
            <button
              className="seal"
              onClick={() => toggle(!open)}
              aria-expanded={open}
              aria-label={open ? "Close vault — crown revealed" : "Open vault"}
            >
              <span>{open ? "Close vault" : "Open vault"}</span>
            </button>
          </>
        )}
      </div>
    </div>
  );
}

const deck = ["crown", "gem", "crown"];
export function TryPair() {
  const [choice, set] = useState<number | null>(null);
  const matched = choice === 2;
  return (
    <div className="sample">
      <small>Interactive preview</small>
      <div className="flex items-center justify-center">
        {deck.map((name, i) => {
          const shown = i === 0 || choice === i;
          return (
            <button
              key={i}
              disabled={!i || matched}
              aria-label={
                shown ? "Revealed " + name : "Reveal vault " + (i + 1)
              }
              aria-pressed={shown}
              onClick={() => set(i === choice ? null : i)}
            >
              <img
                width="100"
                height="100"
                src="/base.webp"
                loading="lazy"
                alt=""
              />
              {shown && <img src={"/" + name + ".webp"} alt="" />}
              <img className="coverLid" src="/lid.webp" alt="" loading="lazy" />
            </button>
          );
        })}
      </div>
      <div role="status">
        {matched
          ? "A pair of crowns!"
          : choice === 1
            ? "A gem. Try the other vault."
            : "Find the matching crown."}
        {matched && <button onClick={() => set(null)}>Reset</button>}
      </div>
    </div>
  );
}
const collection = [
  ["Bronze", "mVault Explorer", "Venture deeper into the campaign."],
  ["Silver", "mCrypt Conqueror", "Follow the vault trail through the crypt."],
  ["Gold", "mRelic Master", "Master the winding path of relics."],
  ["Platinum", "mVault Legend", "Carry your journey into the distant vaults."],
];
export function Medals() {
  const [selected, set] = useState<number | null>(null);
  return (
    <>
      <div className="medals">
        {collection.map(([rarity, name], i) => (
          <figure key={name}>
            <button
              aria-label={"Inspect " + rarity + " badge"}
              aria-pressed={selected === i}
              onClick={() => set(i === selected ? null : i)}
            >
              <img
                src={"/" + rarity.toLowerCase() + ".webp"}
                width="270"
                height="228"
                loading="lazy"
                alt={rarity + " achievement badge"}
              />
              <span>{rarity}</span>
            </button>
          </figure>
        ))}
      </div>
      <div className="inspect" aria-live="polite">
        {selected === null ? (
          "Select a badge to explore it."
        ) : (
          <>
            <strong>{collection[selected][1]}</strong> {collection[selected][2]}
          </>
        )}
      </div>
    </>
  );
}
