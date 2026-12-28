import { chromium } from "playwright";
import { AxeBuilder } from "@axe-core/playwright";
import assert from "node:assert/strict";
import fs from "node:fs";
const base = process.env.SITE_URL || "http://127.0.0.1:4127";
const routes = [
  "",
  "game",
  "about",
  "partners",
  "press",
  "support",
  "privacy",
  "terms",
  "account-deletion",
].map((x) => (x ? "/" + x + "/" : "/"));
const browser = await chromium.launch({
  channel: "chrome",
  args: ["--enable-unsafe-swiftshader"],
});
const issues = [];
const names = new Set(),
  descs = new Set(),
  urls = new Set();
fs.mkdirSync("review", { recursive: true });
try {
  for (const [width, height, mode] of [
    [1440, 900, "desktop"],
    [390, 844, "mobile"],
    [820, 1080, "tablet"],
    [320, 670, "small"],
    [400, 800, "static"],
  ]) {
    const ctx = await browser.newContext({
      viewport: { width, height },
      hasTouch: mode === "mobile",
      reducedMotion: mode === "small" ? "reduce" : "no-preference",
      javaScriptEnabled: mode !== "static",
    });
    const p = await ctx.newPage();
    p.on("pageerror", (e) => issues.push(e.message));
    p.on("response", (r) => {
      if (r.status() >= 400) issues.push(r.url());
    });
    p.on("request", (r) => {
      if (!r.url().startsWith(base) && !r.url().startsWith("data:"))
        issues.push(r.url());
    });
    for (const path of routes) {
      const res = await p.goto(base + path);
      assert.equal(res.status(), 200);
      assert.equal(await p.locator("h1").count(), 1);
      if (path === "/" || path === "/game/") {
        const platforms = p.locator("#download .platforms");
        assert.deepEqual(
          await platforms
            .locator("li")
            .evaluateAll((els) => els.map((el) => el.textContent)),
          [
            "Google Play",
            "App Store",
            "Google Play Games on PC",
            "Browser Challenges",
          ].map((name) => name + "Coming Soon"),
        );
        assert.equal(await platforms.locator("a,button,[tabindex]").count(), 0);
        assert.equal(await platforms.locator(".platform-icon").count(), 4);
        assert.ok(
          await platforms.evaluate((el) =>
            [...el.children].every(
              (li) => li.scrollWidth <= li.clientWidth + 1,
            ),
          ),
        );
      }
      if (
        await p.evaluate(
          () => document.documentElement.scrollWidth > innerWidth,
        )
      )
        issues.push("overflow " + mode + path);
      if (mode === "static") {
        names.add(await p.title());
        descs.add(
          await p.locator("meta[name=description]").getAttribute("content"),
        );
        assert.equal(
          await p.locator("link[rel=canonical]").getAttribute("href"),
          "https://mflipgame.com" + path,
        );
        for (const sel of [
          'meta[property="og:image"]',
          'meta[name="twitter:card"]',
          'script[type="application/ld+json"]',
        ])
          assert.ok(await p.locator(sel).count());
        for (const a of await p
          .locator("a")
          .evaluateAll((els) => els.map((a) => a.href)))
          urls.add(a);
        assert.ok((await p.locator("main").innerText()).length > 150);
        if (path === "/")
          assert.ok(
            (await p.locator("main").innerText()).includes(
              "Follow the guardian",
            ),
          );
        await p.reload();
        continue;
      }
      if (mode === "desktop" || mode === "mobile") {
        const violations = (
          await new AxeBuilder({ page: p })
            .withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"])
            .analyze()
        ).violations;
        for (const v of violations)
          issues.push([mode, path, v.id, v.nodes[0].target]);
      }
      if (mode === "small" && path === "/") {
        await p.locator(".seal").press("Enter");
        assert.equal(
          await p
            .locator(".float")
            .evaluate((e) => getComputedStyle(e).animationName),
          "none",
        );
        await p.locator(".menu").click();
        await p.keyboard.press("Escape");
        assert.equal(
          await p.locator(".menu").getAttribute("aria-expanded"),
          "false",
        );
        assert.equal(await p.locator("canvas").count(), 0);
      }
      if (
        !["desktop", "mobile", "tablet"].includes(mode) ||
        !["/", "/partners/"].includes(path)
      )
        continue;
      await p.evaluate(async () => {
        await document.fonts.ready;
        await Promise.all(
          [...document.images].map((img) => {
            img.loading = "eager";
            return img.decode();
          }),
        );
      });
      await p.waitForTimeout(450);
      await p.screenshot({
        path:
          "review/" + mode + (path === "/" ? "-home" : "-partners") + ".png",
        fullPage: path !== "/",
      });
      if (path !== "/") continue;
      if (mode === "desktop") {
        await p.mouse.move(660, 400);
        await p.waitForTimeout(800);
        console.log("WebGL canvases", await p.locator("canvas").count());
      }
      // The travelling crown must land on the first interactive vault on every layout.
      await p.evaluate(() =>
        scrollTo(
          0,
          (document.querySelector(".prologue").offsetHeight - innerHeight) *
            0.501,
        ),
      );
      await p.waitForTimeout(280);
      const miss = await p.evaluate(() => {
        const [a, b] = [".flying", ".sample button"].map((s) =>
          document.querySelector(s).getBoundingClientRect(),
        );
        return Math.hypot(
          a.x + a.width / 2 - b.x - b.width / 2,
          a.y + a.height / 2 - b.y - b.height / 2,
        );
      });
      assert.ok(miss < 5, mode + " crown alignment " + miss);
      // A single crown changes ownership at landing, including in reverse.
      const seekFrame = async (track, fraction) =>
        p.evaluate(
          ([track, f]) =>
            new Promise((done) => {
              const el = document.querySelector(track);
              scrollTo(
                0,
                scrollY +
                  el.getBoundingClientRect().top +
                  f * (el.offsetHeight - innerHeight),
              );
              requestAnimationFrame(() =>
                requestAnimationFrame(() =>
                  requestAnimationFrame(() => done()),
                ),
              );
            }),
          [track, fraction],
        );
      for (const t of [0.39, 0.5, 0.56, 0.5]) {
        await seekFrame(".prologue", t);
        const layers = await p.evaluate(() =>
          [".flying", ".sample button:first-child img:nth-child(2)"].map(
            (selector) =>
              getComputedStyle(document.querySelector(selector)).visibility ===
              "visible",
          ),
        );
        assert.deepEqual(
          layers,
          t < 0.51 ? [true, false] : [false, true],
          mode + " crown at " + t,
        );
      }
      // Confirm real ScrollTrigger state tracks both directions without remounting.
      for (const [pos, step] of [
        [0.55, 0],
        [0.68, 1],
        [0.82, 2],
        [0.99, 3],
        [0.55, 0],
      ]) {
        await p.evaluate(
          (t) =>
            scrollTo(
              0,
              (document.querySelector(".prologue").offsetHeight - innerHeight) *
                t,
            ),
          pos,
        );
        await p.waitForFunction(
          (i) =>
            document
              .querySelectorAll(".step button")
              [i].getAttribute("aria-expanded") === "true",
          step,
          { timeout: 2400 },
        );
      }
      await p.evaluate(() =>
        scrollTo(0, document.querySelector("#worlds").offsetTop - 60),
      );
      await p.waitForTimeout(200);
      assert.match(
        await p
          .locator(".world:nth-child(2)")
          .evaluate((e) => getComputedStyle(e).clipPath),
        /^circle\(0(?:px|vmax|%)/,
      );
      for (const [label, selector] of Object.entries({
        hero: ".hero",
        demo: "#play",
        crypt: ".world:first-child",
        cobalt: ".world:nth-child(2)",
        guardians: "#guardians",
        legacy: "#legacy",
        social: ".social",
        download: "#download",
        footer: "footer",
      })) {
        const el = p.locator(selector);
        const pin = {
          hero: [".prologue", 0],
          guardians: ["#guardians", 0.9],
          social: [".finale", 0.35],
          download: [".finale", 1],
          demo: [".prologue", 0.55],
          crypt: ["#worlds", 0],
          cobalt: ["#worlds", 0.98],
          legacy: ["#legacy", 0.9],
        }[label];
        if (pin)
          await p.evaluate(([selector, pos]) => {
            const track = document.querySelector(selector);
            scrollTo(
              0,
              scrollY +
                track.getBoundingClientRect().top +
                (track.offsetHeight - innerHeight) * pos,
            );
          }, pin);
        else await el.evaluate((e) => e.scrollIntoView({ block: "center" }));
        await p.waitForTimeout(180);
        if (
          label === "download" ||
          label === "guardians" ||
          label === "social"
        ) {
          const heading = el.locator("h2");
          assert.ok(
            await heading.evaluate((h) => {
              const r = h.getBoundingClientRect();
              return (
                r.top >= 0 &&
                r.bottom <= innerHeight &&
                Number(getComputedStyle(h).opacity) > 0.97
              );
            }),
            mode + " " + label,
          );
        }
        if (mode === "desktop")
          await p.screenshot({ path: "review/" + label + ".png" });
        const use = async (locator) =>
          mode === "mobile" ? locator.tap() : locator.press("Enter");
        if (label === "hero") {
          assert.match(
            await p
              .locator(".painting > picture")
              .evaluate((el) => getComputedStyle(el).clipPath),
            /polygon\(evenodd/,
          );
          const vault = p.locator(".seal");
          await use(vault);
          assert.equal(await vault.getAttribute("aria-expanded"), "true");
          await p.waitForTimeout(950);
          await p.screenshot({ path: "review/" + mode + "-opened.png" });
          await use(vault);
        }
        if (label === "legacy") {
          for (const t of [
            0, 0.04, 0.14, 0.24, 0.3, 0.36, 0.4, 0.48, 0.55, 0.62, 0.7, 0.9,
          ]) {
            await seekFrame("#legacy", t);
            if (t === 0 || t === 0.9) {
              const opacity = await p
                .locator(".medals figure")
                .evaluateAll((items) =>
                  items.map((item) => Number(getComputedStyle(item).opacity)),
                );
              assert.ok(
                opacity.every((n) => (t === 0 ? n < 0.01 : n > 0.99)),
                mode + " assembly " + opacity,
              );
            }
            const clear = await p.evaluate(() => {
              const text = document
                .querySelector(".legacy p")
                .getBoundingClientRect();
              return [...document.querySelectorAll(".medals figure")].every(
                (f) => {
                  const badge = f.querySelector("img").getBoundingClientRect();
                  return (
                    Number(getComputedStyle(f).opacity) < 0.05 ||
                    badge.top >= text.bottom ||
                    badge.right <= text.left ||
                    badge.left >= text.right
                  );
                },
              );
            });
            assert.ok(clear, mode + " text obstructed at " + t);
            const gap = await p.evaluate(
              () =>
                document.querySelector(".legacy p").getBoundingClientRect()
                  .top -
                document.querySelector(".legacy h2").getBoundingClientRect()
                  .bottom,
            );
            assert.ok(gap >= 0, mode + " legacy text gap " + gap + " at " + t);
          }
          assert.equal(
            await p
              .locator(".armour")
              .evaluate((el) => getComputedStyle(el).clipPath),
            "none",
          );
          const badge = p.locator(".medals button").nth(2);
          await use(badge);
          assert.match(
            await p.locator(".inspect").innerText(),
            /mRelic Master/,
          );
          await p.waitForTimeout(550);
          await p.screenshot({ path: "review/" + mode + "-badge.png" });
          await use(badge);
        }
        if (label === "demo") {
          const tiles = p.locator(".sample button");
          await use(tiles.nth(1));
          assert.match(
            await p.locator(".sample [role=status]").innerText(),
            /Try the other/,
          );
          await use(tiles.nth(2));
          assert.match(
            await p.locator(".sample [role=status]").innerText(),
            /pair of crowns/,
          );
          await p.waitForTimeout(500);
          await p.screenshot({ path: "review/" + mode + "-pair.png" });
          await use(p.getByRole("button", { name: "Reset" }));
          for (const i of [1, 2, 3, 0]) {
            const btn = p.locator(".step button").nth(i);
            await btn.click();
            assert.equal(await btn.getAttribute("aria-expanded"), "true");
            await p.locator(".shot > img").evaluate((img) => img.decode());
            await p.waitForTimeout(480);
            if (i === 2)
              await p.screenshot({ path: "review/" + mode + "-match.png" });
          }
        }
      }
    }
    console.log(mode, issues.length);
    await ctx.close();
  }
  assert.equal(names.size, 9);
  assert.equal(descs.size, 9);
  for (const url of urls) {
    if (url.startsWith("mailto:cs@mflipgame.com")) continue;
    assert.ok(url.startsWith(base));
    const target = new URL(url);
    const res = await fetch(target);
    assert.equal(res.status, 200, url);
    if (target.hash)
      assert.ok(
        (await res.text()).includes('id="' + target.hash.slice(1) + '"'),
        url,
      );
  }
  assert.equal((await fetch(base + "/missing-test/")).status, 404);
  console.log("Links", urls.size, "Issues", JSON.stringify(issues));
  assert.deepEqual(issues, []);
} finally {
  await browser.close();
}
