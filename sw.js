// Espectro: primero red sin caché HTTP (para recibir actualizaciones al tiro), caché propia como respaldo sin internet.
const CACHE='espectro-v8';
const CORE=['./','./index.html','./manifest.webmanifest','./icons/icon-192.png','./icons/apple-touch-icon.png'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(CACHE).then(c=>c.addAll(CORE.map(u=>new Request(u,{cache:'reload'})))).then(()=>self.skipWaiting()))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim()))});
self.addEventListener('fetch',e=>{
  const req=e.request;
  if(req.method!=='GET')return;
  const same=new URL(req.url).origin===self.location.origin;
  if(!same&&/abacus\.jasoncameron\.dev|supabase\.co/.test(req.url))return; // contador y cuentas: directo a la red, sin caché
  const net=same?fetch(req.url,{cache:'no-store',credentials:'same-origin'}):fetch(req);
  e.respondWith(net.then(r=>{if(r&&r.ok){const cp=r.clone();caches.open(CACHE).then(c=>c.put(req,cp)).catch(()=>{})}return r})
    .catch(()=>caches.match(req).then(m=>m||caches.match('./index.html'))));
});

// Recordatorio diario (push)
self.addEventListener('push',e=>{let d={};try{d=e.data?e.data.json():{}}catch(_){d={body:e.data&&e.data.text()}}
  e.waitUntil(self.registration.showNotification(d.title||'Espectro',{body:d.body||'Tu pregunta del día te está esperando.',icon:'icons/icon-192.png',badge:'icons/icon-192.png',tag:'espectro-diario',data:{url:d.url||'./'}}))});
self.addEventListener('notificationclick',e=>{e.notification.close();const url=new URL((e.notification.data&&e.notification.data.url)||'./',self.registration.scope).href;
  e.waitUntil(clients.matchAll({type:'window',includeUncontrolled:true}).then(ws=>{for(const w of ws){if(w.url.startsWith(self.registration.scope)&&'focus' in w)return w.focus()}return clients.openWindow(url)}))});
