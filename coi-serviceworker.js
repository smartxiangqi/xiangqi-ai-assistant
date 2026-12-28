/* Cross-origin isolation + offline app shell for GitHub Pages.
 * Keeps the COOP/COEP headers required by browser Pikafish and caches the PWA shell. */
const CACHE = 'xiangqi-assistant-shell-v1';
const SHELL = ['./', './index.html', './manifest.json', './icon.svg', './coi-serviceworker.js', './pikafish-worker-loader.js'];
self.addEventListener('install', event => {
  event.waitUntil((async()=>{const cache=await caches.open(CACHE);try{await cache.addAll(SHELL)}catch(e){} await self.skipWaiting()})());
});
self.addEventListener('activate', event => {
  event.waitUntil((async()=>{for(const key of await caches.keys())if(key!==CACHE)await caches.delete(key);await self.clients.claim()})());
});
self.addEventListener('fetch', event => {
  if(event.request.method!=='GET')return;
  const url=new URL(event.request.url);
  if(url.origin!==self.location.origin)return;
  event.respondWith((async()=>{
    let response;
    try{response=await fetch(event.request);if(response.ok){const cache=await caches.open(CACHE);cache.put(event.request,response.clone())}}
    catch(e){response=await caches.match(event.request)||await caches.match('./index.html')}
    if(!response)return Response.error();
    const headers=new Headers(response.headers);
    headers.set('Cross-Origin-Opener-Policy','same-origin');
    headers.set('Cross-Origin-Embedder-Policy','require-corp');
    headers.set('Cross-Origin-Resource-Policy','cross-origin');
    return new Response(response.body,{status:response.status,statusText:response.statusText,headers});
  })());
});
