const CACHE = 'kod-v4';
const LIBS = ['https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.js',
  'https://cdnjs.cloudflare.com/ajax/libs/jspdf/2.5.1/jspdf.umd.min.js',
  'https://cdnjs.cloudflare.com/ajax/libs/jspdf-autotable/3.8.2/jspdf.plugin.autotable.min.js'];
self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(['./', ...LIBS])).then(() => self.skipWaiting()));
});
// Supprime l’ancienne version gardée sur le téléphone
self.addEventListener('activate', e => e.waitUntil(caches.keys()
  .then(keys => Promise.all(keys.filter(k => k.startsWith('kod-') && k !== CACHE).map(k => caches.delete(k))))
  .then(() => self.clients.claim())));
self.addEventListener('fetch', e => {
  const r = e.request;
  if (r.method !== 'GET') return;
  // Bibliothèques : version fixe, le téléphone n’a pas à les retélécharger
  if (LIBS.includes(r.url)) return e.respondWith(caches.match(r.url).then(saved => saved || fetch(r)));
  // Photos des produits : gardées dès qu’elles ont été vues une fois
  if (r.url.startsWith(new URL('images/', self.registration.scope).href)) return e.respondWith(caches.match(r.url).then(saved => saved || fetch(r).then(res => {
    if (res.ok) { const copy = res.clone(); e.waitUntil(caches.open(CACHE).then(c => c.put(r.url, copy))); }
    return res;
  })));
  if (r.mode !== 'navigate') return;
  // Page : la plus récente, ou la copie gardée si le réseau est absent ou trop lent
  // no-cache : demande toujours au site s’il y a une nouvelle version
  const fresh = fetch(r, { cache: 'no-cache' }).then(res => {
    if (res.ok) { const copy = res.clone(); e.waitUntil(caches.open(CACHE).then(c => c.put('./', copy))); }
    return res;
  });
  const saved = () => caches.match('./');
  const slow = new Promise(done => setTimeout(done, 5000)).then(saved).then(s => s || fresh);
  e.respondWith(Promise.race([fresh, slow]).catch(saved));
});
