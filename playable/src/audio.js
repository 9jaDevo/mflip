function soundEngine() {
  const scale = [523.25,587.33,659.25,783.99,880,1046.5];
  let ctx, bus, muted = false, visible = false;
  function sync() {
    if (!ctx) return;
    const active = visible && !muted;
    bus.gain.value = active ? 1 : 0;
    (active ? ctx.resume() : ctx.suspend()).catch(() => {});
  }
  function tone(hz, length, volume, delay = 0) {
    if (!ctx || muted || !visible) return;
    const osc = ctx.createOscillator(), gain = ctx.createGain();
    const start = ctx.currentTime + delay;
    osc.frequency.value = hz;
    gain.gain.setValueAtTime(0, start);
    gain.gain.linearRampToValueAtTime(volume, start + .009);
    gain.gain.exponentialRampToValueAtTime(.0001, start + length);
    osc.connect(gain).connect(bus);
    osc.start(start);
    osc.stop(start + length);
  }
  return {
    activate() {
      if (ctx || muted || !visible) return;
      try {
        ctx = new (window.AudioContext || window.webkitAudioContext)();
        bus = ctx.createGain();
        bus.connect(ctx.destination);
        sync();
      } catch { ctx = null; }
    },
    visible(value) { visible = value; sync(); },
    toggle() { muted = !muted; sync(); return muted; },
    flip() { tone(280,.09,.065); },
    miss() { tone(180,.15,.08); tone(125,.15,.055,.09); },
    match(n) {
      const hz = scale[Math.min(n,6)-1];
      tone(hz,.38,.16); tone(hz*2,.21,.044,.025);
    }
  };
}
