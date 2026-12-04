---
---
const VERSION = '{{ site.time | date: "%s" }}';
const CACHE_NAME = 'maximeorefice-' + VERSION;

const PRECACHE_URLS = [
  '/',
  '/notes/',
  '/livres/',
  '/offline/',
  // Same ?v= URLs the pages use (see _includes/head.html, _layouts/default.html).
  // Never precache the bare /assets/main.css: Cloudflare may still hold an older copy of it.
  '/assets/main.css?v=' + VERSION,
  '/assets/darkmode.js?v=' + VERSION,
  '/assets/header.js?v=' + VERSION,
  '/assets/lazyload.js?v=' + VERSION,
  '/assets/tables.js?v=' + VERSION,
  '/assets/reading-progress.js?v=' + VERSION,
  '/assets/books-pagination.js?v=' + VERSION,
  '/assets/fonts/atkinson-bold.woff',
  '/assets/fonts/atkinson-regular.woff',
  {% for post in site.posts %}'{{ post.url }}',
  {% endfor %}
];

// Keep the full URL, ?v=... included: each build's assets are distinct entries, so a
// page can never be paired with another build's CSS/JS. Old caches are dropped on activate.
function cacheUrl(request) {
  return request.url;
}

self.addEventListener('install', event => {
  event.waitUntil(
    caches.open(CACHE_NAME).then(cache =>
      Promise.all(PRECACHE_URLS.map(url => cache.add(url).catch(() => null)))
    )
  );
  self.skipWaiting();
});

self.addEventListener('activate', event => {
  event.waitUntil(
    caches.keys().then(keys =>
      Promise.all(keys.filter(k => k !== CACHE_NAME).map(k => caches.delete(k)))
    )
  );
  self.clients.claim();
});

self.addEventListener('fetch', event => {
  const { request } = event;
  const url = new URL(request.url);

  if (url.origin !== self.location.origin || request.method !== 'GET') return;

  const key = cacheUrl(request);

  if (request.mode === 'navigate') {
    // Cache-first: serve cached page immediately, refresh in background while online
    event.respondWith(
      caches.match(key, { ignoreVary: true }).then(cached => {
        if (cached) {
          fetch(request).then(response => {
            if (response.ok) caches.open(CACHE_NAME).then(c => c.put(key, response.clone()));
          }).catch(() => {});
          return cached;
        }
        // Not cached yet: hit the network, cache the result
        return fetch(request)
          .then(response => {
            if (response.ok) caches.open(CACHE_NAME).then(c => c.put(key, response.clone()));
            return response;
          })
          .catch(() => caches.match('/offline/', { ignoreVary: true }));
      })
    );
  } else {
    // Assets: cache-first, fallback to network
    event.respondWith(
      caches.match(key, { ignoreVary: true }).then(cached => {
        if (cached) return cached;
        return fetch(request).then(response => {
          if (response.ok) caches.open(CACHE_NAME).then(c => c.put(key, response.clone()));
          return response;
        });
      })
    );
  }
});
