import {
  WebGLRenderer,
  Scene,
  OrthographicCamera,
  OctahedronGeometry,
  MeshStandardMaterial,
  Mesh,
  DirectionalLight,
  AmbientLight,
} from "three";
export function mount(host: HTMLElement) {
  const renderer = new WebGLRenderer({
    alpha: true,
    antialias: true,
    powerPreference: "low-power",
  });
  const scene = new Scene(),
    cam = new OrthographicCamera(-1, 1, 1, -1, 0.1, 100);
  cam.position.z = 10;
  const sun = new DirectionalLight(0xffedca, 4);
  sun.position.set(3, 6, 4);
  scene.add(sun, new AmbientLight(0xbfefff, 1.6));
  const geo = new OctahedronGeometry(),
    mat = new MeshStandardMaterial({
      color: 0x16e2d1,
      roughness: 0.27,
      metalness: 0.25,
    });
  const jewels = [
    [0.57, 0.21, 12],
    [0.938, 0.73, 17],
    [0.475, 0.64, 8],
  ].map(([x, y, r]) => {
    const mesh = new Mesh(geo, mat);
    scene.add(mesh);
    mesh.scale.set(r, r * 1.5, r);
    return { mesh, x, y };
  });
  host.append(renderer.domElement);
  let w = 1,
    h = 1,
    px = 0,
    py = 0,
    frame = 0;
  const resize = new ResizeObserver(() => {
    w = host.clientWidth;
    h = host.clientHeight;
    renderer.setSize(w, h);
    cam.right = w;
    cam.left = 0;
    cam.top = h;
    cam.bottom = 0;
    cam.updateProjectionMatrix();
  });
  resize.observe(host);
  const pointer = (e: PointerEvent) => {
    px = e.clientX / w - 0.5;
    py = e.clientY / h - 0.5;
  };
  window.addEventListener("pointermove", pointer);
  function draw(t: number) {
    jewels.forEach(({ mesh, x, y }, i) => {
      mesh.position.set(
        x * w + px * 30,
        (1 - y) * h + 12 * Math.sin(t / 900 + i) + py * 22,
        0,
      );
      mesh.rotation.set(0.32, t / 1450 + i, 0.45 * Math.cos(t / 2000 + i));
    });
    renderer.render(scene, cam);
    frame = requestAnimationFrame(draw);
  }
  const hero = host.closest(".hero")!;
  let visible = false;
  const sync = () => {
    cancelAnimationFrame(frame);
    if (visible && !hero.classList.contains("scrubbing") && !document.hidden)
      frame = requestAnimationFrame(draw);
  };
  const changes = new MutationObserver(sync);
  changes.observe(hero, { attributes: true, attributeFilter: ["class"] });
  const io = new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    sync();
  });
  io.observe(host);
  document.addEventListener("visibilitychange", sync);
  return () => {
    io.disconnect();
    changes.disconnect();
    document.removeEventListener("visibilitychange", sync);
    resize.disconnect();
    cancelAnimationFrame(frame);
    window.removeEventListener("pointermove", pointer);
    geo.dispose();
    mat.dispose();
    renderer.dispose();
    renderer.domElement.remove();
  };
}
