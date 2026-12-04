const CACHE_NAME = "townmart-shell-v21";
const SHELL_FILES = [
  "./",
  "./index.html",
  "./team-login.html",
  "./styles.css",
  "./manifest.webmanifest",
  "./assets/townmart-app-icon.svg",
  "./assets/townmart-app-icon-192.png",
  "./assets/townmart-app-icon-512.png",
  "./assets/sleepydevs-coding-cat-logo.png",
  "./js/app.js",
  "./js/firebase.js",
  "./js/mock-data.js",
  "./dashboard.html",
  "./products.html",
  "./checkout.html",
  "./owner.html",
  "./js/owner-config.js",
];
const scopeUrl = (path) => new URL(path, self.registration.scope).href;

self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(CACHE_NAME).then((cache) => cache.addAll(SHELL_FILES.map(scopeUrl))));
  self.skipWaiting();
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys().then((keys) => Promise.all(
      keys.filter((key) => key.startsWith("townmart-shell-") && key !== CACHE_NAME)
        .map((key) => caches.delete(key)),
    )),
  );
  self.clients.claim();
});

self.addEventListener("fetch", (event) => {
  const request = event.request;
  if (request.method !== "GET" || new URL(request.url).origin !== self.location.origin) return;
  if (request.mode === "navigate") {
    event.respondWith(fetch(request).then((response) => {
      const copy = response.clone();
      caches.open(CACHE_NAME).then((cache) => cache.put(request, copy));
      return response;
    }).catch(async () => (await caches.match(request)) || caches.match(scopeUrl("./index.html"))));
    return;
  }
  event.respondWith(caches.match(request).then((cached) => cached || fetch(request).then((response) => {
    if (response.ok) {
      const copy = response.clone();
      caches.open(CACHE_NAME).then((cache) => cache.put(request, copy));
    }
    return response;
  })));
});
