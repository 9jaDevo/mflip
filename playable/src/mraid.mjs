// Inlined only in Unity and AppLovin builds. Keep this function self-contained.
export function attachMraid(game, host, android, ios, waitForTap) {
  const mraid = host.mraid;
  let initialized = false;
  function ready() {
    if (initialized) return;
    initialized = true;
    const view = game(() => {
      const url = /android/i.test(host.navigator.userAgent) ? android : ios;
      if (!url || !mraid) return false;
      mraid.open(url);
      return true;
    }, waitForTap);
    if (!mraid) {
      view(true);
      return;
    }
    mraid.addEventListener('viewableChange', view);
    view(mraid.isViewable());
  }
  if (mraid) {
    if (mraid.getState() === 'loading') mraid.addEventListener('ready', ready);
    else ready();
  } else if (host.location.protocol === 'file:') {
    // Local standalone preview without an ad container or destination.
    ready();
  }
}
