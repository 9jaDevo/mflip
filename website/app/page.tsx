import { Vault, Medals } from "./interactions";
import { Availability, Picture, metadataFor, Schema, origin } from "./ui";
import { Demo, Relics } from "./motion";
export const metadata = metadataFor(
  "/",
  "mFlip | Fantasy Memory Puzzle Game",
  "Flip golden vaults, match hidden relics and outsmart ancient guardians. Explore mFlip, a fantasy memory puzzle adventure for mobile and PC.",
);
export default function Home() {
  return (
    <>
      <link
        rel="preload"
        as="image"
        type="image/avif"
        imageSrcSet="/hero-sm.avif 800w, /hero.avif 1672w"
        fetchPriority="high"
      />
      <Schema
        data={{
          "@type": "VideoGame",
          name: "mFlip",
          url: origin + "/",
          image: origin + "/preview.jpg",
          genre: ["Puzzle", "Memory"],
          description: metadata.description,
          publisher: {
            "@type": "Organization",
            name: "EC Limited",
            email: "cs@mflipgame.com",
          },
        }}
      />
      <div className="journey prologue">
        <div className="stage">
          <section className="hero">
            <div aria-hidden className="astral">
              <div className="dial" />
              <div className="dial inner" />
            </div>
            <Vault />
            <Relics />
            <div className="wrap relative">
              <div className="eyebrow">A fantasy memory game</div>
              <h1>
                Memory is
                <br />
                your <em>weapon.</em>
              </h1>
              <p>
                Unlock ancient vaults. Outsmart legendary guardians.
                <br className="wide" /> Master the unknown.
              </p>
              <div className="actions">
                <a className="btn" href="#play">
                  <span aria-hidden="true">▶</span> Explore gameplay
                </a>
                <a className="btn glass" href="#download">
                  Get mFlip <span aria-hidden="true">↓</span>
                </a>
              </div>
            </div>
            <a className="down" aria-label="Scroll to gameplay" href="#play">
              ⌄
            </a>
          </section>
          <Demo />
          <div className="magic" aria-hidden>
            <div className="halo" />
            <img
              className="flying"
              src="/crown.webp"
              alt=""
              width="220"
              height="220"
            />
            {Array.from({ length: 16 }, (_, i) => (
              <i key={i} />
            ))}
          </div>
        </div>
      </div>
      <section className="journey" id="worlds">
        <div className="stage">
          {[
            [
              "sun",
              "Sunlit Crypt",
              "Your journey begins in sandstone halls. Look for the flash of a relic before the vaults seal shut.",
            ],
            [
              "blue",
              "Cobalt Catacombs",
              "Follow the trail below the temple. Deep in the crystal caverns, frost seals the vaults and guardians shift the board.",
            ],
          ].map(([n, t, p]) => (
            <article className="world" key={n}>
              <Picture name={n} />
              <div aria-hidden className="light" />
              <div className="haze" aria-hidden />
              <div className="columns" aria-hidden>
                <i />
                <i />
              </div>
              <div className="wrap">
                <div className="eyebrow">Explore the realms</div>
                <h2>{t}</h2>
                <p>{p}</p>
              </div>
            </article>
          ))}
          <div className="door" aria-hidden>
            <div className="dial" />
            <div className="dial inner" />
          </div>
        </div>
      </section>
      <div id="guardians" className="journey encounter">
        <div className="stage">
          <section className="wrap split">
            <figure>
              <div className="sentinel">
                <Picture
                  name="guardian"
                  alt="Runic Sentinel in golden armour"
                />
                <div className="ward" aria-hidden />
                <div aria-hidden className="armour">
                  <Picture name="guardian" />
                </div>
                <div className="eyes" aria-hidden />
                <div className="spark" aria-hidden />
              </div>
              <figcaption>Runic Sentinel · Promotional concept art</figcaption>
            </figure>
            <div>
              <div className="eyebrow">Meet the guardians</div>
              <h2>
                Trust your <em>memory?</em>
              </h2>
              <p>
                The Runic Sentinel tests how well you follow a moving target.
                Watch the warning glow, track the swap and find your pair again.
              </p>
              <a className="link" href="/game/#rivals">
                Meet your rivals →
              </a>
            </div>
          </section>
        </div>
      </div>
      <div className="journey treasury" id="legacy">
        <section className="legacy center stage">
          <div className="orbit" aria-hidden>
            <div className="dial" />
          </div>
          <div className="wrap">
            <div className="eyebrow">The collection</div>
            <h2>
              Build your <em>Legacy.</em>
            </h2>
            <p>
              From a first clean board to a hard-won guardian victory, turn your
              proudest moments into a collection of rare badges.
            </p>
            <Medals />
          </div>
        </section>
      </div>
      <div className="journey finale">
        <div className="stage">
          <section className="wrap split social">
            <div>
              <div className="eyebrow">Connected play · Coming soon</div>
              <h2>
                One board.
                <br />
                <em>Two rivals.</em>
              </h2>
              <p>
                Share a favourite victory as a card or send a browser challenge.
                Friends play the same board in their own time. Daily Vaults,
                competitive leagues and seasonal events give you new reasons to
                come back.
              </p>
              <a className="link" href="/support/">
                Explore the FAQ →
              </a>
            </div>
            <figure className="cards">
              <img
                src="/match.webp"
                loading="lazy"
                width="720"
                height="930"
                alt="Double match against the Runic Sentinel in mFlip"
              />
              <img
                src="/season.webp"
                alt="Example mMonthly Sovereign seasonal title share card"
                width="600"
                height="750"
                loading="lazy"
              />
              <figcaption>Gameplay &amp; sample share card</figcaption>
            </figure>
          </section>
          <Availability />
        </div>
      </div>
    </>
  );
}
