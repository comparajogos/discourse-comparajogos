// iOS ignores the address while the app is open, so the open page goes there
// by itself. A page that does not answer gets the normal path.
async function openComparaPage(url) {
  if (!/iPhone|iPad/.test(navigator.userAgent)) return self.clients.openWindow(url);

  const pages = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
  const page = pages.find((client) => client.visibilityState === "visible") || pages[0];
  if (!page) return self.clients.openWindow(url);

  page.focus().catch(() => {});
  let answered = false;
  // A page that is waking up or still loading can miss the first requests.
  for (let attempt = 0; attempt < 6 && !answered; attempt++) {
    const channel = new MessageChannel();
    channel.port1.onmessage = () => (answered = true);
    page.postMessage({ comparaUrl: url }, [channel.port2]);
    await new Promise((resolve) => setTimeout(resolve, 200));
  }
  if (!answered) return self.clients.openWindow(url);
}

// Compara links leave the forum, so an open forum tab cannot route to them.
const openForumWindow = self.focusOrOpenWindow;

self.focusOrOpenWindow = function (event) {
  const { url, baseUrl } = event.notification.data;

  return url?.startsWith("/../")
    ? openComparaPage(baseUrl + url)
    : openForumWindow(event);
};

const buildForumOptions = self.buildNotificationOptions;

self.buildNotificationOptions = function (payload) {
  const options = buildForumOptions(payload);
  options.icon = payload.action_data?.image || payload.action_data?.icon || options.icon;
  return options;
};
