import type { gsap as GSAP } from "gsap";

/** The height of each native scroll track sets the playback distance.
 * Sticky stages keep the focus fixed without intercepting wheel or touch. */
export function story(
  gsap: typeof GSAP,
  mobile: boolean,
  context: gsap.Context,
) {
  const root = document.querySelector("main")!;
  const vault = root.querySelector<HTMLElement>(".float");
  if (!vault) return;
  root.classList.add("cinema");
  const timeline = (trigger: string) =>
    gsap.timeline({
      defaults: { ease: "power2.inOut" },
      scrollTrigger: {
        trigger,
        start: "top top",
        end: "bottom bottom",
        scrub: true,
        // Only the crown destination and badge flight paths read pixel geometry.
        invalidateOnRefresh: trigger === ".prologue" || trigger === ".treasury",
      },
    });
  const intro = timeline(".prologue");
  const offset = (axis: "x" | "y") => () => {
    // Measure the resting slot, independent of the camera tilt at this frame.
    const target = root.querySelector<HTMLElement>(".sample button")!;
    const stage = root.querySelector<HTMLElement>(".stage")!;
    let value =
      axis === "x"
        ? (target.offsetWidth - stage.clientWidth) / 2
        : (target.offsetHeight - stage.clientHeight) / 2;
    for (
      let el: HTMLElement | null = target;
      el && el !== stage;
      el = el.offsetParent as HTMLElement | null
    )
      value += axis === "x" ? el.offsetLeft : el.offsetTop;
    return value;
  };
  const hero = root.querySelector<HTMLElement>(".hero")!;
  const demo = root.querySelector<HTMLElement>(".prologue #play")!;
  let lastStep = 0;
  const updateFocus = () => {
    const showing = intro.time() > 2.5;
    const index = Math.min(
      3,
      Math.max(0, Math.floor((intro.time() - 3.55) / 0.82)),
    );
    if (index !== lastStep) {
      lastStep = index;
      demo.dispatchEvent(new CustomEvent("story-step", { detail: index }));
    }
    hero.inert = showing;
    demo.inert = !showing;
    hero.classList.toggle("scrubbing", intro.progress() > 0.001);
  };
  // Move the chest into the centre while the temple retreats.
  intro
    .fromTo(
      ".astral",
      { opacity: 0, scale: 0.58, rotation: -20 },
      { opacity: 1, scale: 1.22, rotation: 8, duration: 1.15 },
      0,
    )
    .to(".astral", { scale: 2.6, opacity: 0, duration: 1.25 }, 1.68);
  intro.eventCallback("onUpdate", updateFocus);
  intro
    .to(
      ".hero .wrap > *",
      {
        xPercent: -36,
        y: mobile ? -110 : -35,
        autoAlpha: 0,
        stagger: 0.06,
        duration: 0.72,
      },
      0,
    )
    .to(".seal,.down", { autoAlpha: 0, duration: 0.21 }, 0)
    .to(".painting > picture", { opacity: 0, duration: 0.54 }, 0)
    .to(".interior,.relics", { opacity: 0, duration: 0.42 }, 0)
    .to(".scene", { yPercent: mobile ? -32 : 4, duration: 1.15 }, 0)
    .to(
      vault,
      {
        xPercent: mobile ? 0 : -24.5,
        rotationY: mobile ? 0 : -13,
        rotationZ: -5,
        scale: mobile ? 1.03 : 1.2,
        transformPerspective: 1550,
        duration: 1.1,
      },
      0,
    )
    .fromTo(
      ".halo",
      { scale: 0.2, opacity: 0 },
      { scale: 1.12, opacity: 1, rotation: 60, duration: 0.8 },
      0.25,
    )
    .to(
      ".lid",
      {
        yPercent: -12,
        rotationX: 39,
        rotationZ: 6,
        transformPerspective: 950,
        duration: 0.78,
      },
      0.87,
    )
    .to(".chest", { yPercent: 9, duration: 0.75 }, 0.92)
    .to(".jewel", { yPercent: 9, duration: 0.85 }, 0.82)
    .fromTo(
      ".flying",
      { scale: 0, rotationY: -42, xPercent: -50, yPercent: -40 },
      { scale: 1, rotationY: 0, xPercent: -50, yPercent: -50, duration: 0.82 },
      1.04,
    )
    .set(".magic i", { visibility: "visible" }, 1.13)
    .to(
      ".magic i",
      {
        x: (i) => Math.cos((i * Math.PI) / 8) * innerWidth * 0.64,
        y: (i) => Math.sin((i * Math.PI) / 8) * innerHeight * 0.68,
        rotation: 270,
        scale: 2,
        opacity: 0,
        stagger: 0.018,
        duration: 1.35,
      },
      1.14,
    )
    .to(
      ".scene",
      { scale: 1.37, yPercent: 22, autoAlpha: 0, duration: 0.79 },
      1.68,
    )
    .to(
      ".halo",
      { scale: 2.4, rotation: 155, opacity: 0, duration: 1.12 },
      1.86,
    )
    .to(".hero", { autoAlpha: 0, duration: 0.73 }, 2.17)
    .fromTo(demo, { autoAlpha: 0 }, { autoAlpha: 1, duration: 0.61 }, 1.96)
    .from(
      ".prologue .shot",
      {
        rotationY: mobile ? 45 : 63,
        scale: 0.36,
        xPercent: mobile ? 0 : -82,
        transformPerspective: 1000,
        duration: 1.06,
      },
      1.99,
    )
    .fromTo(
      mobile ? ".prologue #play>div" : ".prologue #play>div>*",
      {
        x: mobile ? 0 : -85,
        y: mobile ? 44 : 0,
        opacity: 0,
      },
      { opacity: 1, x: 0, y: 0, stagger: 0.055, duration: 0.62 },
      2.34,
    )
    .to(
      ".flying",
      {
        x: offset("x"),
        y: offset("y"),
        rotationY: 0,
        scale: () =>
          root.querySelector(".sample button")!.clientWidth /
          root.querySelector(".flying")!.clientWidth,
        ease: "sine.inOut",
        duration: 1.48,
      },
      1.95,
    )
    // Offset the centre of the flight without losing the destination on resize.
    .to(
      ".magic",
      {
        x: mobile ? "24vw" : "-6vw",
        y: mobile ? "1svh" : "-8svh",
        duration: 0.74,
        ease: "sine.inOut",
        yoyo: true,
        repeat: 1,
      },
      1.95,
    )
    .to(
      ".flying",
      { rotation: -14, duration: 0.74, yoyo: true, repeat: 1 },
      1.95,
    )
    .set(
      ".sample button:first-child img:nth-child(2)",
      { visibility: "visible" },
      3.44,
    )
    .set(".flying", { visibility: "hidden" }, 3.44)
    .fromTo(
      ".sample button:first-child",
      { filter: "brightness(1.9)" },
      { filter: "brightness(1)", duration: 0.39 },
      3.44,
    )
    .to({}, { duration: 2.98 });
  updateFocus();
  // Warm each scene a viewport ahead. The same initializer services jumps
  // and keyboard focus without waiting for an intersection callback.
  const pending = new Map<Element, () => void>();
  const observer = new IntersectionObserver(
    (entries) => {
      for (const entry of entries)
        if (entry.isIntersecting) pending.get(entry.target)?.();
    },
    { rootMargin: "110% 0px" },
  );
  function prepare(selector: string, build: () => typeof intro) {
    const section = root.querySelector(selector)!;
    let track: typeof intro | undefined;
    const ready = () => {
      if (!track)
        context.add(() => {
          observer.unobserve(section);
          pending.delete(section);
          track = build();
          track.scrollTrigger!.refresh();
        });
      return track!;
    };
    pending.set(section, ready);
    observer.observe(section);
    return ready;
  }

  // Travel through a circular carved gateway. Both paintings share a vanishing point.
  prepare("#worlds", () => {
    const worlds = timeline("#worlds");
    worlds
      .fromTo(
        ".world:first-child .haze",
        { xPercent: -12, yPercent: 16 },
        { xPercent: 18, yPercent: -14, duration: 2.3, ease: "none" },
        0,
      )
      .fromTo(
        ".world:nth-child(2) .haze",
        { xPercent: 14, yPercent: -10 },
        { xPercent: -9, yPercent: 7, duration: 2.4, ease: "none" },
        1.3,
      )
      .to(
        ".world:first-child picture",
        { scale: 1.65, xPercent: mobile ? -4 : -14, duration: 3 },
        0,
      )
      .to(
        ".world:first-child .columns i",
        { xPercent: (i) => (i ? 128 : -128), scale: 1.6, duration: 1.6 },
        0,
      )
      .to(
        ".world:first-child .wrap",
        {
          xPercent: mobile ? 0 : -46,
          yPercent: mobile ? 110 : 0,
          scale: 1.25,
          opacity: 0,
          duration: 1.05,
        },
        0.12,
      )
      .to(
        ".world:first-child .light",
        { xPercent: -26, opacity: 1, duration: 1.6 },
        0,
      )
      .fromTo(
        ".door",
        { scale: 0, rotation: -115 },
        { scale: 1, rotation: 0, duration: 1.2 },
        0.35,
      )
      .fromTo(
        ".world:nth-child(2)",
        { clipPath: "circle(0vmax at 50% 50%)" },
        { clipPath: "circle(15vmax at 50% 50%)", duration: 1.2 },
        0.35,
      )
      .set(".world:nth-child(2) .wrap", { visibility: "hidden" }, 0)
      .set(".world:nth-child(2) .wrap", { visibility: "visible" }, 2.54)
      .to(".door .inner", { rotation: -200, duration: 2.3 }, 0.4)
      .to(
        ".world:nth-child(2)",
        { clipPath: "circle(78vmax at 50% 50%)", duration: 1.43 },
        1.55,
      )
      .to(".door", { scale: 5.2, rotation: 92, duration: 1.43 }, 1.55)
      .fromTo(
        ".world:nth-child(2) picture",
        { scale: 1.75 },
        { scale: 1.04, duration: 2.4 },
        1.2,
      )
      .fromTo(
        ".world:nth-child(2) .wrap>*",
        { y: 90, opacity: 0 },
        {
          y: 0,
          opacity: 1,
          stagger: 0.11,
          duration: 0.75,
          immediateRender: true,
        },
        2.54,
      )
      .from(
        ".world:nth-child(2) .columns i",
        { xPercent: (i) => (i ? 120 : -120), duration: 1.2 },
        2.35,
      )
      .to(
        ".world:nth-child(2) .light",
        { opacity: 0.85, xPercent: 10, duration: 1.5 },
        2.15,
      )
      .to({}, { duration: 0.45 });
    return worlds;
  });
  const badges = prepare(".treasury", () => {
    const badges = timeline(".treasury");
    badges
      .from(
        ".treasury .wrap>h2",
        {
          scale: mobile ? 1.03 : 1.1,
          transformOrigin: "50% 100%",
          rotationX: 22,
          transformPerspective: 900,
          duration: 1,
        },
        0,
      )
      .fromTo(
        ".orbit",
        { scale: 0.35, rotation: -65, opacity: 0.1 },
        { scale: 1.5, rotation: 100, opacity: 0.55, duration: 3 },
        0,
      )
      .fromTo(
        ".medals figure",
        {
          x: (i) => innerWidth * [-0.72, mobile ? 0.77 : -0.24, -0.18, 0.71][i],
          y: (i) => innerHeight * [0.34, mobile ? 0.26 : 0.76, 0.82, 0.41][i],
          rotationY: (i) => (i % 2 ? -245 : 245),
          rotationZ: (i) => [-70, 42, -48, 82][i],
          transformPerspective: 850,
          scale: 1.45,
          opacity: 0,
        },
        {
          opacity: 1,
          x: 0,
          y: 0,
          rotationY: 0,
          rotationZ: 0,
          scale: 1,
          stagger: 0.34,
          duration: 1.35,
        },
        0,
      )
      .fromTo(
        ".medals button",
        { filter: "brightness(.45)" },
        { filter: "brightness(1.8)", duration: 0.45, stagger: 0.34 },
        0.62,
      )
      .to(
        ".medals button",
        { filter: "brightness(1)", duration: 0.48, stagger: 0.34 },
        1.07,
      )
      .fromTo(
        ".medals button",
        { "--glint": "-40%" },
        { "--glint": "145%", stagger: 0.2, duration: 0.7 },
        1.65,
      )
      .fromTo(
        ".inspect",
        { opacity: 0, y: 24 },
        { opacity: 1, y: 0, duration: 0.42 },
        2.18,
      )
      .to({}, { duration: 0.74 });
    return badges;
  });
  // Keep both exposures registered to the original portrait. Light travels
  // from the eyes to the breastplate before revealing the surrounding hall.
  const guardian = prepare("#guardians", () => {
    const guardian = timeline("#guardians");
    guardian
      .from(
        ".sentinel",
        {
          xPercent: mobile ? 0 : 58,
          yPercent: mobile ? 60 : 0,
          scale: mobile ? 1.48 : 1.68,
          rotationY: -14,
          rotationX: 7,
          transformPerspective: 1300,
          duration: 1.86,
        },
        0.1,
      )
      .fromTo(
        ".sentinel>picture",
        { filter: "brightness(.16) saturate(.55)" },
        { filter: "brightness(1) saturate(1)", duration: 1.25 },
        0.68,
      )
      .fromTo(
        ".sentinel",
        { "--edge": "24%" },
        { "--edge": "180%", duration: 1.13 },
        0.82,
      )
      .fromTo(
        ".ward",
        { xPercent: -45, yPercent: 14, opacity: 0.28 },
        { xPercent: 50, yPercent: -20, opacity: 0.84, duration: 1.5 },
        0,
      )
      .to(".ward", { opacity: 0, duration: 0.44 }, 1.5)
      .fromTo(".eyes", { opacity: 0 }, { opacity: 1, duration: 0.46 }, 0.08)
      .to(".eyes", { opacity: 0, duration: 1.05 }, 0.66)
      .fromTo(
        ".armour",
        { "--shine": "0%", opacity: 0 },
        { "--shine": "110%", opacity: 1, duration: 1.35, ease: "sine.inOut" },
        0.14,
      )
      .to(".armour", { opacity: 0, duration: 0.49 }, 1.49)
      .fromTo(
        ".spark",
        { scale: 0.12, opacity: 0 },
        { scale: 1.1, opacity: 0.93, duration: 0.46 },
        0.53,
      )
      .to(".spark", { opacity: 0, duration: 0.6 }, 1.02)
      .fromTo(
        ".encounter figcaption,.encounter .split>div>*",
        {
          x: mobile ? 0 : 90,
          y: mobile ? 55 : 0,
          clipPath: "inset(0 100% 0 0)",
          opacity: 0,
        },
        {
          opacity: 1,
          x: 0,
          y: 0,
          clipPath: "inset(-8% -8% -8% -8%)",
          stagger: 0.085,
          duration: 0.68,
        },
        1.17,
      )
      .to({}, { duration: 0.64 });
    return guardian;
  });
  const finish = prepare(".finale", () => {
    const finish = timeline(".finale");
    finish
      .from(
        ".cards img:first-child",
        {
          xPercent: mobile ? 21 : -62,
          yPercent: mobile ? -50 : 0,
          rotationY: -54,
          rotationX: 15,
          transformPerspective: 1350,
          scale: 1.26,
          duration: 1.1,
        },
        0,
      )
      .from(
        ".cards img:nth-child(2)",
        {
          xPercent: -80,
          rotationY: 96,
          rotationX: -14,
          rotationZ: -26,
          opacity: 0,
          transformPerspective: 970,
          duration: 1.05,
        },
        0.18,
      )
      .fromTo(
        ".social>div>*,.cards figcaption",
        { y: 54, opacity: 0 },
        { opacity: 1, y: 0, stagger: 0.09, duration: 0.6 },
        0.3,
      )
      .to(
        ".cards img:first-child",
        { rotationY: 12, yPercent: -5, rotationZ: -9, duration: 0.93 },
        1.1,
      )
      .to(
        ".cards img:nth-child(2)",
        { rotationY: -12, yPercent: 6, scale: 1.06, duration: 0.79 },
        1.24,
      )
      .to(
        ".social>div,.cards figcaption",
        { y: -70, autoAlpha: 0, duration: 0.58 },
        1.95,
      )
      .to(
        ".cards img:first-child",
        {
          xPercent: -180,
          rotation: -27,
          rotationY: 54,
          yPercent: -100,
          duration: 1,
        },
        2.04,
      )
      .to(
        ".cards img:nth-child(2)",
        {
          xPercent: 148,
          rotation: 28,
          rotationY: -50,
          yPercent: 92,
          duration: 1,
        },
        2.04,
      )
      .fromTo(
        ".closing",
        { clipPath: "inset(50% 0%)", scale: 1.45 },
        { clipPath: "inset(0% 0%)", scale: 1, duration: 1.22 },
        2.22,
      )
      .fromTo(
        ".closing h2",
        {
          scale: mobile ? 1.03 : 1.16,
          letterSpacing: mobile ? "-0.04em" : "0.01em",
        },
        { scale: 1, letterSpacing: "-0.053em", duration: 0.92 },
        2.5,
      )
      .fromTo(
        ".closing .wrap> :not(ul)",
        {
          rotationX: 65,
          transformPerspective: 800,
          opacity: 0,
          y: 85,
        },
        { y: 0, rotationX: 0, opacity: 1, duration: 0.79, stagger: 0.08 },
        2.6,
      )
      .fromTo(
        ".closing li",
        {
          opacity: 0,
          rotationX: 28,
          rotationY: (i) => (i % 2 ? -12 : 12),
          transformPerspective: 950,
          y: mobile ? 32 : 56,
          z: -70,
        },
        {
          opacity: 1,
          rotationX: 0,
          rotationY: 0,
          y: 0,
          z: 0,
          duration: 0.72,
          stagger: 0.13,
          ease: "power2.out",
        },
        2.93,
      )
      .fromTo(
        ".closing li",
        { "--beam": "-40%" },
        { "--beam": "145%", duration: 0.67, stagger: 0.13, ease: "sine.inOut" },
        3.14,
      )
      .to({}, { duration: 0.55 });
    gsap.fromTo(
      ".giant",
      {
        rotationX: 65,
        scale: 0.76,
        letterSpacing: "0.015em",
        transformOrigin: "50% 100%",
        transformPerspective: 1200,
        backgroundPosition: "100% 0%",
      },
      {
        rotationX: 0,
        scale: 1,
        letterSpacing: "-0.047em",
        backgroundPosition: "0% 0%",
        ease: "power1.out",
        scrollTrigger: {
          trigger: ".giant",
          start: "top bottom",
          end: "max",
          scrub: true,
        },
      },
    );
    return finish;
  });
  const seek = (track: typeof intro, fraction: number) => {
    const { start, end } = track.scrollTrigger!;
    window.scrollTo(0, start + (end - start) * fraction);
    track.progress(fraction);
  };
  const jump = () => {
    if (location.hash === "#play") seek(intro, 3.65 / intro.duration());
    if (location.hash === "#guardians") seek(guardian(), 0.9);
    if (location.hash === "#download") seek(finish(), 1);
    if (location.hash === "#legacy") seek(badges(), 0.87);
  };
  const skip = (event: Event) => {
    event.preventDefault();
    const { hash } = event.currentTarget as HTMLAnchorElement;
    if (location.hash !== hash) history.pushState(null, "", hash);
    jump();
    if (hash === "#play")
      demo.querySelector("button")?.focus({ preventScroll: true });
  };
  const shortcuts = document.querySelectorAll(
    'a[href="#play"],a[href="/#legacy"],a[href="/#guardians"],a[href="#download"],a[href="/#download"]',
  );
  shortcuts.forEach((el) => el.addEventListener("click", skip));
  const medals = root.querySelector(".medals")!;
  const focusBadge = () => {
    if (badges().progress() < 0.74) seek(badges(), 0.87);
  };
  medals.addEventListener("focusin", focusBadge);
  const followFocus = (event: FocusEvent) => {
    const item = event.target as HTMLElement;
    if (item.closest(".encounter") && guardian().progress() < 0.8)
      seek(guardian(), 0.9);
    if (
      item.closest(".social") &&
      (finish().progress() < 0.29 || finish().progress() > 0.43)
    )
      seek(finish(), 0.36);
  };
  root.addEventListener("focusin", followFocus);
  window.addEventListener("hashchange", jump);
  // ScrollTrigger batches the initial layout pass. Only direct links need
  // immediate measurements before their first seek.
  const frame = requestAnimationFrame(() => {
    if (!location.hash) return;
    if (location.hash === "#play") intro.scrollTrigger!.refresh();
    jump();
  });
  return () => {
    observer.disconnect();
    pending.clear();
    root.removeEventListener("focusin", followFocus);
    cancelAnimationFrame(frame);
    medals.removeEventListener("focusin", focusBadge);
    hero.inert = demo.inert = false;
    hero.classList.remove("scrubbing");
    root.classList.remove("cinema");
    window.removeEventListener("hashchange", jump);
    shortcuts.forEach((el) => el.removeEventListener("click", skip));
  };
}
