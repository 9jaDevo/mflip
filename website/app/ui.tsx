import { Platforms } from "./platforms";
export const links = [
  ["game", "The game"],
  ["about", "About"],
  ["partners", "Partners"],
  ["press", "Press kit"],
  ["support", "Support"],
  ["privacy", "Privacy"],
  ["terms", "Terms"],
  ["account-deletion", "Account deletion"],
];
export function Logo() {
  return (
    <a className="logo" href="/" aria-label="mFlip home">
      <img src="/icon.png" alt="" width="46" height="46" />
      mFlip
    </a>
  );
}
export const origin = "https://mflipgame.com";
export function metadataFor(path: string, title: string, description: string) {
  const url = origin + path;
  return {
    title,
    description,
    alternates: { canonical: url },
    icons: { icon: "/favicon.png", apple: "/icon.png" },
    openGraph: {
      title,
      description,
      url,
      siteName: "mFlip",
      type: "website",
      images: [
        {
          url: origin + "/preview.jpg",
          width: 1200,
          height: 630,
          alt: "Golden mFlip vault in a violet temple",
        },
      ],
    },
    twitter: {
      card: "summary_large_image",
      title,
      description,
      images: [origin + "/preview.jpg"],
    },
  };
}
export function Schema({ data }: { data: object }) {
  return (
    <script
      type="application/ld+json"
      dangerouslySetInnerHTML={{
        __html: JSON.stringify({
          "@context": "https://schema.org",
          ...data,
        }).replaceAll("<", "\\u003c"),
      }}
    />
  );
}
export function Availability() {
  return (
    <section id="download" className="center closing">
      <Picture name="blue" />
      <div className="wrap">
        <span className="eyebrow">Platform availability</span>
        <h2>
          Take the vault <em>with you.</em>
        </h2>
        <Platforms />
      </div>
    </section>
  );
}
export function Picture({
  name,
  alt = "",
  priority = false,
}: {
  name: string;
  alt?: string;
  priority?: boolean;
}) {
  return (
    <picture>
      <source
        type="image/avif"
        srcSet={"/" + name + "-sm.avif 800w, /" + name + ".avif 1672w"}
      />
      <img
        src={"/" + name + ".webp"}
        alt={alt}
        fetchPriority={priority ? "high" : "auto"}
        loading={priority ? "eager" : "lazy"}
      />
    </picture>
  );
}
