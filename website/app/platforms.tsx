type Release = {
  verifiedUrl: `https://${string}`;
  badge?: { src: `/badges/${string}`; alt: string };
};
type Platform = {
  id: "android" | "ios" | "pc" | "web";
  name: string;
  host: string;
  release: Release | null;
};

// Only set release after approval of the public listing. Badges are optional
// unmodified local assets, reviewed separately from the destination.
const platforms: readonly Platform[] = [
  {
    id: "android",
    name: "Google Play",
    host: "play.google.com",
    release: null,
  },
  { id: "ios", name: "App Store", host: "apps.apple.com", release: null },
  {
    id: "pc",
    name: "Google Play Games on PC",
    host: "play.google.com",
    release: null,
  },
  {
    id: "web",
    name: "Browser Challenges",
    host: "play.mflipgame.com",
    release: null,
  },
];

function Icon({ id }: { id: Platform["id"] }) {
  if (id === "android" || id === "pc")
    return (
      <img
        className="platform-icon"
        loading="lazy"
        width="44"
        height="44"
        alt=""
        src={id === "android" ? "/google-play.svg" : "/play-games-pc.svg"}
      />
    );
  return (
    <svg
      viewBox="0 0 48 48"
      width="44"
      height="44"
      className="platform-icon"
      fill="none"
      stroke="currentColor"
      strokeWidth="2.5"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      {id === "ios" ? (
        <>
          <rect x="11" y="4" width="26" height="40" rx="6" />
          <path d="M21 8h6M21 40h6" />
          <path
            d="M24 15Q25 23 32 24Q25 25 24 33Q23 25 16 24Q23 23 24 15"
            fill="currentColor"
            strokeWidth="1"
          />
        </>
      ) : (
        <>
          <circle cx="24" cy="24" r="19" />
          <ellipse cx="24" cy="24" rx="8.5" ry="19" />
          <path d="M5 24h38M9 13q15 8 30 0M9 35q15-8 30 0" />
        </>
      )}
    </svg>
  );
}

function PlatformTile({ platform }: { platform: Platform }) {
  const { release, id, name, host } = platform;
  const label = (
    <>
      <Icon id={id} />
      <span className="platform-label">
        {name}
        <small>
          {release
            ? id === "web"
              ? "Play in browser"
              : "View listing"
            : "Coming Soon"}
        </small>
      </span>
    </>
  );
  if (!release) return <span className="platform-face">{label}</span>;
  const url = new URL(release.verifiedUrl);
  if (
    url.origin !== "https://" + host ||
    url.username ||
    url.password ||
    url.pathname === "/" ||
    (release.badge && !/^\/badges\/[\w.-]+\.(svg|png)$/.test(release.badge.src))
  )
    throw new Error("Invalid platform configuration for " + id);
  return (
    <a className="platform-face" href={release.verifiedUrl}>
      {release.badge ? (
        <img
          className="platform-badge"
          src={release.badge.src}
          alt={release.badge.alt}
        />
      ) : (
        label
      )}
    </a>
  );
}

export function Platforms() {
  return (
    <>
      <p>
        {platforms.some((p) => p.release)
          ? "Find mFlip on your platform."
          : "mFlip is coming to mobile, PC and the web."}
      </p>
      <ul className="platforms" aria-label="Platform availability">
        {platforms.map((platform) => (
          <li key={platform.id} data-platform={platform.id}>
            <PlatformTile platform={platform} />
          </li>
        ))}
      </ul>
    </>
  );
}
