// Compara links leave the forum, so an open forum tab cannot route to them.
const openForumWindow = self.focusOrOpenWindow;

self.focusOrOpenWindow = function (event) {
  const { url, baseUrl } = event.notification.data;

  return url?.startsWith("/../")
    ? self.clients.openWindow(baseUrl + url)
    : openForumWindow(event);
};

const buildForumOptions = self.buildNotificationOptions;

self.buildNotificationOptions = function (payload) {
  const options = buildForumOptions(payload);
  options.icon = payload.action_data?.icon || options.icon;
  return options;
};
