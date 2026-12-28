import { links, origin } from "./ui";
export const dynamic = "force-static";
export default function sitemap() {
  return [
    { url: origin + "/" },
    ...links.map(([slug]) => ({ url: origin + "/" + slug + "/" })),
  ];
}
