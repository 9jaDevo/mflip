import { Availability, Picture, metadataFor, Schema, origin } from "../ui";
import { Demo } from "../motion";
type Info = [string, string, string, ...[string, string][]];
const pages: Record<string, Info> = {
  game: [
    "Inside the vault",
    "Learn how to play mFlip, a treasure matching game where guardians can move the pieces you remember.",
    "sun",
    [
      "Your pace, your adventure",
      "Explore the campaign offline, revisit a favourite board or choose Assist Mode for a longer look and more time to think.",
    ],
    [
      "Meet your rivals",
      "Track the Vault Mimic as it shuffles your treasures. Outsmart the Runic Sentinel in the Sunlit Crypt. Deeper in the catacombs, the Cobalt Mimic brings frost and the Obsidian Warden watches over a field of shifting vaults.",
    ],
    [
      "Leave a mark",
      "Collect achievements, personalise your profile and turn a milestone into a shareable poster.",
    ],
  ],
  about: [
    "A game of memory",
    "mFlip is a fantasy puzzle adventure by EC Limited, based in FCT Abuja, Nigeria.",
    "blue",
    [
      "The moment between flips",
      "You remember a key in the corner. Then the guardian moves two vaults. Is it still there? That moment of doubt is at the heart of mFlip.",
    ],
    [
      "Room to explore",
      "We want players to feel at home whether they have a minute on a phone or a quiet evening at a PC. The journey starts with a small board and opens into new realms, guardian encounters and a growing collection of relics.",
    ],
    [
      "Behind mFlip",
      "EC Limited develops mFlip in FCT Abuja, Nigeria. Reach our team for press, support and business enquiries.",
    ],
  ],
  partners: [
    "Partner with mFlip",
    "Explore investment, grants, technology programmes and brand partnerships with EC Limited, the Abuja team behind mFlip.",
    "guardian",
    [
      "Built for short sessions",
      "mFlip pairs a memory matching game with a continuing fantasy adventure. Playable builds already feature guardian battles, accessible play options and illustrated achievement collections. Here are three scenes from the game.",
    ],
    [
      "Across devices",
      "Players can progress offline. We plan to expand access across mobile, PC and browser challenges, rolling out connected play in stages as demand grows. We welcome support from programmes focused on games, creative technology and cloud access.",
    ],
    [
      "Events worth sharing",
      "Daily Vaults, seasonal competitions and friend challenges give communities a shared puzzle to talk about. Public competition is coming soon.",
    ],
    [
      "Commercial opportunities",
      "Our model includes optional purchases, subscriptions, advertising and family-safe sponsorship. Opportunities include subtle vault emblems, themed map artwork and sponsored weekend tournaments. Every placement requires review.",
    ],
    [
      "Speak with EC Limited",
      "Contact our team in FCT Abuja, Nigeria about investment, grant programmes or brand partnerships. Include your organisation and the opportunity you have in mind.",
    ],
  ],
  press: [
    "Press room",
    "Download the mFlip icon, wordmark, promotional artwork, gameplay images and a short description for editorial use.",
    "hero",
    [
      "About the game",
      "mFlip is a fantasy memory puzzle game by EC Limited. Players uncover matching relics, track shifting vaults and face ancient guardians across a growing adventure.",
    ],
    [
      "Media kit",
      "Gameplay captures are cropped to the play area. Identify the illustrated vault and guardian scenes as promotional artwork. Credit mFlip / EC Limited and keep the lowercase m in mFlip.",
    ],
    [
      "Press enquiries",
      "For interviews, additional materials or permission for commercial use, contact EC Limited.",
    ],
  ],
  support: [
    "Player support",
    "Find answers about playing mFlip, supported devices, account recovery, competition and partnerships.",
    "blue",
    [
      "What is mFlip?",
      "mFlip is a fantasy memory game by EC Limited. Match hidden relics to open a path through ancient vaults.",
    ],
    [
      "How do you play mFlip?",
      "Study the opening glimpse. Select two vaults to reveal their relics. Remember mismatches to find the remaining pairs.",
    ],
    [
      "What makes mFlip different?",
      "Guardians can rearrange vaults. Follow their movement and remember where each treasure lands.",
    ],
    [
      "Which devices support mFlip?",
      "Android, iPhone and Windows through Google Play Games on PC are planned. Browser challenges are also coming soon.",
    ],
    [
      "Does mFlip have competitive challenges?",
      "Daily Vaults, leagues and tournaments are planned for connected play. Public competition is currently closed.",
    ],
    [
      "How can I recover my progress?",
      "Use the same linked gaming account on a supported device. Keep the original installation until recovery succeeds. Uninstalling can erase local guest saves.",
    ],
    [
      "How can brands partner with mFlip?",
      "Email EC Limited about a themed world, a branded vault or a sponsored tournament.",
    ],
    [
      "Need help?",
      "Include your device model and a short description. Keep passwords, payment details and login codes private.",
    ],
  ],
  privacy: [
    "Privacy information",
    "Review website privacy information and the choices planned for mFlip players.",
    "blue",
    [
      "Visiting this website",
      "This preview uses locally hosted artwork and fonts. Hosting and network providers may process request information such as IP addresses to deliver and protect the site. Email enquiries go to EC Limited.",
    ],
    [
      "Game privacy preview",
      "Connected features may use account identifiers to restore progress. Store providers handle purchases. Players can manage supported consent choices in settings and play locally.",
    ],
    [
      "Policy status",
      "The game privacy policy is pending review ahead of launch. For questions or data requests, contact EC Limited in FCT Abuja, Nigeria.",
    ],
  ],
  terms: [
    "Terms of use",
    "Find information about mFlip preview materials, availability and the status of game terms.",
    "sun",
    [
      "Preview status",
      "This site introduces mFlip ahead of public release. Features and availability may change. Store links and dates will appear when confirmed.",
    ],
    [
      "Media use",
      "Please credit mFlip and EC Limited when covering the game. Contact the team for permission to use the artwork commercially.",
    ],
    [
      "Game terms",
      "Final game terms are pending review. Contact EC Limited for questions about the preview.",
    ],
  ],
  "account-deletion": [
    "Delete your account",
    "How to request mFlip account deletion, what happens to saved progress and how to manage subscriptions.",
    "blue",
    [
      "In the game",
      "Open Settings, choose Account & Preferences, then Delete account. Review both confirmation screens and verify your identity if prompted. Keep the app connected until deletion is confirmed.",
    ],
    [
      "Without the app",
      "Email EC Limited with the subject “mFlip account deletion”. Include your platform and sign-in method. We may ask you to verify ownership. Never send passwords, authentication codes or payment details.",
    ],
    [
      "What happens to your data",
      "Deletion removes associated cloud progress, achievement records and profile data. Local data on other devices may need to be cleared separately. Minimal transaction and fraud prevention records may be retained for legal and security reasons. Retention periods are under review.",
    ],
    [
      "Subscriptions",
      "Manage or cancel subscriptions separately in your store account. Account deletion alone does not cancel recurring billing.",
    ],
  ],
};
type Props = { params: Promise<{ slug: string }> };
export const dynamicParams = false;
export function generateStaticParams() {
  return Object.keys(pages).map((slug) => ({ slug }));
}
export async function generateMetadata({ params }: Props) {
  const { slug } = await params,
    [title, description] = pages[slug];
  return metadataFor("/" + slug + "/", title + " | mFlip", description);
}
export default async function Page({ params }: Props) {
  const { slug } = await params,
    [heading, description, art, ...sections] = pages[slug];
  return (
    <>
      <Schema
        data={
          slug === "support"
            ? {
                "@type": "FAQPage",
                mainEntity: sections.map(([name, text]) => ({
                  "@type": "Question",
                  name,
                  acceptedAnswer: { "@type": "Answer", text },
                })),
              }
            : {
                "@type": slug === "about" ? "AboutPage" : "WebPage",
                name: heading,
                url: origin + "/" + slug + "/",
                description,
                publisher: {
                  "@type": "Organization",
                  name: "EC Limited",
                  email: "cs@mflipgame.com",
                },
              }
        }
      />
      <section className="cover">
        <Picture priority name={art} />
        <div className="wrap">
          <span className="eyebrow">mFlip</span>
          <h1>{heading}</h1>
          <p>{description}</p>
        </div>
      </section>
      {slug === "game" && <Demo />}
      <article className="article">
        {sections.map(([title, copy], i) => (
          <section
            key={title}
            id={title === "Meet your rivals" ? "rivals" : undefined}
          >
            <h2>{title}</h2>
            <p>{copy}</p>
            {((slug === "partners" && i === 0) ||
              title === "Meet your rivals" ||
              title === "Media kit") && (
              <div className="captures">
                {["swap", "match", "obsidian"].map((n, j) => (
                  <figure key={n}>
                    <img
                      src={"/" + n + ".webp"}
                      alt={
                        [
                          "Vault Mimic swap",
                          "Runic Sentinel double match",
                          "Obsidian Warden board",
                        ][j]
                      }
                      loading="lazy"
                      width="720"
                      height="930"
                    />
                    <figcaption>
                      {["Vault Mimic", "Runic Sentinel", "Obsidian Warden"][j]}
                    </figcaption>
                  </figure>
                ))}
              </div>
            )}
            {title === "Media kit" && (
              <a href="/mflip-press.zip" download>
                Download media kit (ZIP) ↓
              </a>
            )}
          </section>
        ))}
        {slug === "game" ? (
          <a href="/#worlds">Discover the realms →</a>
        ) : (
          <a
            href={
              "mailto:cs@mflipgame.com" +
              (slug === "account-deletion"
                ? "?subject=mFlip%20account%20deletion"
                : "")
            }
          >
            cs@mflipgame.com ↗
          </a>
        )}
      </article>
      {slug === "game" && <Availability />}
    </>
  );
}
