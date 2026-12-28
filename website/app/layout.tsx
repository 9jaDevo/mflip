import "./site.css";
import "./story.css";
import localFont from "next/font/local";
import { Nav, Motion } from "./motion";
import { Logo, links } from "./ui";

const manrope = localFont({
  src: "../node_modules/@fontsource-variable/manrope/files/manrope-latin-wght-normal.woff2",
  weight: "200 800",
  display: "swap",
  variable: "--manrope",
});
export default function Layout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en" className={manrope.variable}>
      <body>
        <noscript>
          <style>
            {
              ".sample,.inspect,.step button b{display:none!important}.step button,.medals button{pointer-events:none}"
            }
          </style>
        </noscript>
        <a className="skip" href="#main">
          Skip to content
        </a>
        <header>
          <div className="wrap flex items-center justify-between">
            <Logo />
            <Nav />
          </div>
        </header>
        <main id="main">{children}</main>
        <footer>
          <div className="wrap">
            <div className="flex flex-wrap justify-between gap-8">
              <div>
                <Logo />
                <p>
                  EC Limited
                  <br />
                  FCT Abuja, Nigeria
                </p>
                <a href="mailto:cs@mflipgame.com">cs@mflipgame.com</a>
              </div>
              {[
                [0, 1, 2],
                [3, 4],
                [5, 6, 7],
              ].map((group, i) => (
                <div key={i}>
                  <strong>{["Explore", "Community", "Information"][i]}</strong>
                  {group.map((j) => (
                    <a key={j} href={"/" + links[j][0] + "/"}>
                      {links[j][1]}
                    </a>
                  ))}
                </div>
              ))}
            </div>
            <div className="giant" aria-hidden="true">
              mFlip
            </div>
            <div className="flex justify-between py-6 border-t border-white/20">
              <small>© EC Limited</small>
              <a href="#main">Back to top ↑</a>
            </div>
          </div>
        </footer>
        <Motion />
      </body>
    </html>
  );
}
