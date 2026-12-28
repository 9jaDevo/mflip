"use client";
import { useEffect, useRef, useState } from "react";
import { TryPair } from "./interactions";
import { story } from "./story";
import { links } from "./ui";
export function Nav() {
  const [open, toggle] = useState(false);
  const button = useRef<HTMLButtonElement>(null);
  return (
    <nav
      aria-label="Main"
      onKeyDown={(e) => {
        if (e.key === "Escape") {
          toggle(false);
          button.current?.focus();
        }
      }}
    >
      <button
        ref={button}
        className="menu"
        aria-expanded={open}
        aria-controls="navigation"
        onClick={() => toggle(!open)}
      >
        {open ? "Close ×" : "Menu ☰"}
      </button>
      <div
        id="navigation"
        className={open ? "show" : ""}
        onClick={() => toggle(false)}
      >
        {[
          [links[0][1], "/game/"],
          ["Worlds", "/#worlds"],
          ["Guardians", "/#guardians"],
          ["Legacy", "/#legacy"],
          ["Partners", "/partners/"],
        ].map(([name, url]) => (
          <a key={url} href={url}>
            {name}
          </a>
        ))}
      </div>
      <a className="btn" href="/#download" onClick={() => toggle(false)}>
        Get mFlip <span aria-hidden="true">↓</span>
      </a>
      <noscript>
        <style>
          {
            "@media(max-width:900px){.menu{display:none!important} #navigation{display:flex!important;flex-flow:row wrap!important;position:static!important;padding:8px!important;gap:9px!important}header{position:relative!important}header .wrap{flex-wrap:wrap}}"
          }
        </style>
      </noscript>
    </nav>
  );
}
const steps = [
  [
    "Reveal",
    "Open a vault and spot the relic inside. The opening glimpse is your chance to plan a route.",
    "peek",
  ],
  [
    "Remember",
    "Keep track of each symbol as the lids close. Try remembering a corner first.",
    "mimic",
  ],
  [
    "Match",
    "Open two vaults with the same relic to clear a pair. Chain matches to grow your combo.",
    "match",
  ],
  [
    "Master",
    "Follow the guardian’s warning. When the vaults trade places, their treasures travel with them.",
    "swap",
  ],
];
export function Demo() {
  const [step, set] = useState(0);
  const panel = useRef<HTMLElement>(null);
  useEffect(() => {
    const el = panel.current!;
    const change = (event: Event) => set((event as CustomEvent<number>).detail);
    el.addEventListener("story-step", change);
    return () => el.removeEventListener("story-step", change);
  }, []);
  return (
    <section ref={panel} id="play" className="wrap split">
      <div>
        <div className="eyebrow">How to play</div>
        <h2>
          Find the <em>pair.</em>
        </h2>
        <p>
          mFlip is a fantasy memory puzzle game. Clear the board by matching
          relics hidden inside golden vaults.
        </p>
        {steps.map(([title, copy], i) => (
          <div key={title} className="step">
            <button aria-expanded={step === i} onClick={() => set(i)}>
              <span>0{i + 1}</span>
              {title}
              <b>{step === i ? "−" : "+"}</b>
            </button>
            <p>{copy}</p>
          </div>
        ))}
      </div>
      <figure className="shot">
        <img
          key={step}
          width="720"
          height="930"
          src={"/" + steps[step][2] + ".webp"}
          loading="lazy"
          alt={"mFlip gameplay — " + steps[step][0]}
        />
        <figcaption aria-live="polite">Gameplay · {steps[step][0]}</figcaption>
        <TryPair />
      </figure>
    </section>
  );
}
const motion = "(prefers-reduced-motion: no-preference)";
export function Motion() {
  useEffect(() => {
    if (!document.querySelector(".journey")) return;
    let active = true,
      dispose = () => {};
    const available = matchMedia(
      motion +
        " and (min-width:901px) and (min-height:640px), " +
        motion +
        " and (max-width:900px) and (min-height:690px)",
    );
    let idle = 0;
    let timer = 0;
    const clearStartup = () => {
      window.removeEventListener("load", schedule);
      window.removeEventListener("scroll", start);
      if (idle) window.cancelIdleCallback(idle);
      clearTimeout(timer);
    };
    const start = () => {
      if (!available.matches) return;
      clearStartup();
      available.removeEventListener("change", start);
      Promise.all([import("gsap"), import("gsap/ScrollTrigger")])
        .then(([{ gsap }, { ScrollTrigger }]) => {
          if (!active) return;
          gsap.registerPlugin(ScrollTrigger);
          const mm = gsap.matchMedia();
          mm.add(
            {
              desktop: motion + " and (min-width:901px) and (min-height:640px)",
              mobile: motion + " and (max-width:900px) and (min-height:690px)",
            },
            (ctx) => story(gsap, Boolean(ctx.conditions?.mobile), ctx),
          );
          dispose = () => mm.revert();
        })
        .catch(() => {
          /* Keep the pre-rendered walkthrough when chunks are unavailable. */
        });
    };
    const schedule = () => {
      if (typeof window.requestIdleCallback === "function") {
        idle = window.requestIdleCallback(start, { timeout: 900 });
      } else {
        timer = window.setTimeout(start, 120);
      }
    };
    available.addEventListener("change", start);
    if (available.matches && innerWidth <= 900 && !location.hash) {
      // Give the static hero a chance to paint before GSAP measures the page.
      window.addEventListener("scroll", start, { passive: true });
      if (document.readyState === "complete") schedule();
      else window.addEventListener("load", schedule, { once: true });
    } else {
      start();
    }
    return () => {
      clearStartup();
      available.removeEventListener("change", start);
      active = false;
      dispose();
    };
  }, []);
  return null;
}
export function Relics() {
  const holder = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const el = holder.current!,
      mq = matchMedia(motion + " and (min-width: 960px)");
    let stop = () => {},
      alive = true;
    const hero = el.closest("section")!;
    const tilt = (e: PointerEvent) => {
      if (!mq.matches || e.pointerType !== "mouse") return;
      hero.style.setProperty(
        "--dx",
        (e.clientX / window.innerWidth - 0.5) * 16 + "px",
      );
      hero.style.setProperty(
        "--dy",
        (e.clientY / window.innerHeight - 0.5) * 10 + "px",
      );
    };
    const reset = () => {
      hero.style.removeProperty("--dx");
      hero.style.removeProperty("--dy");
    };
    hero.addEventListener("pointermove", tilt);
    hero.addEventListener("pointerleave", reset);
    const start = () => {
      stop();
      if (mq.matches && navigator.hardwareConcurrency > 4)
        import("./relics")
          .then(({ mount }) => {
            if (alive && mq.matches) stop = mount(el);
          })
          .catch(() => {});
    };
    window.addEventListener("pointermove", start, { once: true });
    mq.addEventListener("change", start);
    return () => {
      alive = false;
      hero.removeEventListener("pointermove", tilt);
      hero.removeEventListener("pointerleave", reset);
      window.removeEventListener("pointermove", start);
      mq.removeEventListener("change", start);
      stop();
    };
  }, []);
  return <div className="relics" ref={holder} aria-hidden />;
}
