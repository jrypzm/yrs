// Only a measurement: how long does each way of getting one song take? Nothing is kept.
import { execSync } from "child_process"; import fs from "fs";
const ms = () => performance.now(), out = [], say = s => { console.log(s); out.push(s) };
const UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";
const vids = ["aqz-KE-bpKQ", "jfKfPfyJRdk", "dQw4w9WgXcQ", "kJQP7kiw5Fk", "9bZkp7q19f0"];
async function t(name, f) { const a = ms(); let r, e; try { r = await f() } catch (x) { e = x } say(`${name}: ${((ms() - a) / 1000).toFixed(2)} s ${e ? "FAILED " + String(e).slice(0, 160) : ""}`); return r }
async function text(u, h = {}) { const r = await fetch(u, { headers: h }); const x = await r.text(); return { x, n: x.length, s: r.status } }
async function player(id, c, visitor, sts) {
  const r = await fetch("https://www.youtube.com/youtubei/v1/player?prettyPrint=false", { method: "POST", headers: { "Content-Type": "application/json", "X-YouTube-Client-Name": String(c.id), "X-YouTube-Client-Version": c.v, "User-Agent": c.ua, "X-Goog-Visitor-Id": visitor, Origin: "https://www.youtube.com" },
    body: JSON.stringify({ context: { client: { clientName: c.n, clientVersion: c.v, hl: "en", gl: "US", visitorData: visitor, ...c.x } }, videoId: id, contentCheckOk: true, racyCheckOk: true, playbackContext: { contentPlaybackContext: sts ? { signatureTimestamp: sts } : {} } }) });
  const b = await r.text(); return { j: JSON.parse(b), n: b.length, s: r.status }
}
const VISION = { n: "VISIONOS", v: "1.02", id: 101, ua: UA, x: { deviceMake: "Apple", deviceModel: "RealityDevice17,1", osName: "visionOS", osVersion: "26.5.23O471" } };
const VISION0 = { n: "VISIONOS", v: "0.1", id: 101, ua: UA, x: { deviceMake: "Apple", deviceModel: "RealityDevice14,1", osName: "VISION_OS", osVersion: "1.3", platform: "MOBILE" } };
say("== the old way, step by step");
const page = await t("watch page", () => text(`https://www.youtube.com/watch?v=${vids[2]}&bpctr=9999999999&has_verified=1`, { "User-Agent": "Mozilla/5.0", "accept-language": "en-US,en" }));
say(`  ${page?.n} letters, status ${page?.s}`);
let js = page?.x.match(/"(?:jsUrl|PLAYER_JS_URL)":"([^"]+)"/)?.[1];
if (!js) { const f = await text("https://www.youtube.com/iframe_api"); const p = f.x.match(/player\\?\/([0-9a-f]{8})\\?\//)?.[1]; js = p && `/s/player/${p}/player_ias.vflset/en_US/base.js` }
say("  player code at " + js);
if (js) { const b = await t("YouTube's player code", () => text("https://www.youtube.com" + js)); say(`  ${b?.n} letters`); fs.writeFileSync("base.js", b.x);
  fs.writeFileSync("solve.cjs", `const vm=require("vm"),fs=require("fs"),d=process.argv[2];const c=vm.createContext({});const run=x=>vm.runInContext(x,c);run(fs.readFileSync("shim.js","utf8"));
  for(const f of ["meriyah.umd.js","astring.umd.js","yt_ejs_helper.js"])run(fs.readFileSync(d+f,"utf8"));const T=()=>Number(process.hrtime.bigint())/1e9;c.src=fs.readFileSync("base.js","utf8");
  let a=T();run("globalThis.tree=meriyah.parse(src);1");console.log("  only reading the code: "+(T()-a).toFixed(2)+" s, memory "+Math.round(process.memoryUsage().rss/1048576)+" MB");run("tree=null");
  c.inp=JSON.stringify({type:"player",player:c.src,requests:[{type:"n",challenges:["ZdZIqFPQK-Ty8wId"]},{type:"sig",challenges:[]}],output_preprocessed:false});a=T();let o;try{o=run("JSON.stringify(jsc(JSON.parse(inp)))").slice(0,150)}catch(e){o="FAILED "+String(e).slice(0,150)}
  console.log("  all of it: "+(T()-a).toFixed(2)+" s, "+o+", memory "+Math.round(process.memoryUsage().rss/1048576)+" MB")`);
  for (const d of ["./", "./new/"]) for (const [n, f] of [["as on a computer", ""], ["as in an iPhone app (no fast mode)", "--jitless"]]) { say((d == "./" ? "the app's version, " : "the newest version, ") + n); try { say(execSync(`node ${f} --stack-size=8000 solve.cjs ${d}`, { timeout: 200000, stdio: ["ignore", "pipe", "ignore"] }).toString().trimEnd()) } catch (e) { say("  failed " + String(e).slice(0, 200)) } } }
say("== the new way");
let visitor = "";
await t("a visitor number (once, then kept)", async () => { const r = await text("https://www.youtube.com/sw.js_data", { "User-Agent": UA }); visitor = r.x.match(/"(Cg[\w%-]{20,})"/)?.[1] || ""; say(`  ${r.n} letters, found ${visitor.length}`) });
visitor = decodeURIComponent(visitor);
const urls = [];
for (const c of [VISION, VISION0]) for (const id of vids) { const r = await t(`ask as ${c.n} ${c.v} for ${id}`, () => player(id, c, visitor)); if (!r) continue; const p = r.j.playabilityStatus, a = (r.j.streamingData?.adaptiveFormats || []).filter(f => f.mimeType.startsWith("audio"));
  say(`  ${r.n} letters, ${p?.status} ${p?.reason || ""}; ${a.map(f => f.itag + (f.isDrc ? "drc" : "") + ":" + Math.round((f.averageBitrate || f.bitrate) / 1000) + "k" + (f.url ? "" : " no link")).join(" ")}; ads ${(r.j.adSlots || []).length + (r.j.adPlacements || []).length}`);
  const m = a.find(f => f.itag === 140 && f.url); if (m && !urls.find(u => u.id === id)) urls.push({ id, url: m.url, n: +m.contentLength }) }
say("== search in YouTube Music");
const runs = o => (o?.runs || []).map(x => x.text).join("");
for (const q of ["blinding lights", "sade pearls", "tum hi ho", "weightless marconi union"]) await t(`search "${q}"`, async () => {
  const r = await fetch("https://music.youtube.com/youtubei/v1/search?prettyPrint=false", { method: "POST", headers: { "Content-Type": "application/json", "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/140.0 Safari/537.36", Origin: "https://music.youtube.com", "X-Goog-Visitor-Id": visitor }, body: JSON.stringify({ context: { client: { clientName: "WEB_REMIX", clientVersion: "1.20261130.01.00", hl: "en", gl: "US" } }, query: q, params: "EgWKAQIIAWoMEA4QChADEAQQCRAF" }) });
  const b = await r.text(), found = []; say(`  ${b.length} letters, status ${r.status}`); const walk = o => { if (o && typeof o == "object") { if (o.musicResponsiveListItemRenderer) found.push(o.musicResponsiveListItemRenderer); else Object.values(o).forEach(walk) } }; walk(JSON.parse(b));
  for (const f of found.slice(0, 3)) { const c = f.flexColumns.map(x => runs(x.musicResponsiveListItemFlexColumnRenderer.text)), im = f.thumbnail?.musicThumbnailRenderer?.thumbnail?.thumbnails?.at(-1)?.url, id = f.playlistItemData?.videoId; say(`  ${id} ${c.join(" | ")} ${im?.slice(0, 40)}`);
    if (im) { const big = im.replace(/=w\d+-h\d+.*/, "=w1200-h1200-l90-rj"); const p = await fetch(big); say(`    cover ${p.status} ${Math.round((await p.arrayBuffer()).byteLength / 1024)} KB`) }
    if (id) vids.unshift(id) } });
for (const id of [...new Set(vids)].slice(0, 12)) for (const c of [VISION, VISION0]) { if (urls.find(u => u.id === id)) break; const r = await player(id, c, visitor).catch(() => 0); if (!r) continue; const m = (r.j.streamingData?.adaptiveFormats || []).find(f => f.itag === 140 && f.url); say(`${id} ${c.v} ${r.j.playabilityStatus?.status} ${r.j.playabilityStatus?.reason || ""} ${m ? "140 at " + m.averageBitrate : ""}`); if (m) urls.push({ id, url: m.url, n: +m.contentLength }) }
urls.reverse();
say("== fetching the song itself");
async function get(u, h) { const r = await fetch(u, { headers: { "User-Agent": UA, ...h } }); if (!r.ok) throw r.status; let n = 0; for await (const c of r.body) n += c.length; return n }
const lanes = async (u, n, size, k, q) => { const p = []; for (let s = 0; s < n; s += size) p.push([s, Math.min(s + size, n) - 1]); let i = 0; await Promise.all(Array.from({ length: k }, async () => { while (i < p.length) { const [a, b] = p[i++]; q ? await get(`${u}&range=${a}-${b}`) : await get(u, { Range: `bytes=${a}-${b}` }) } })) };
for (const { id, url, n } of urls.slice(0, 6)) { say(`${id}: ${(n / 1048576).toFixed(1)} MB`); const w = async (name, f) => { const a = ms(); try { await Promise.race([f(), new Promise((_, x) => setTimeout(() => x("too slow, stopped at 40 s"), 40000))]); const s = (ms() - a) / 1000; say(`  ${name}: ${s.toFixed(2)} s, ${(n / 1048576 / s).toFixed(1)} MB/s`) } catch (e) { say(`  ${name}: ${e}`) } };
  await w("one request, bytes=0-", () => get(url, { Range: "bytes=0-" })); await w("one request, exact range", () => get(url, { Range: `bytes=0-${n - 1}` })); await w("one after another, 10 MB", () => lanes(url, n, 10 << 20, 1)); await w("5 at once, 2 MB (the app now)", () => lanes(url, n, 2 << 20, 5)); await w("4 at once, 1 MB", () => lanes(url, n, 1 << 20, 4)); await w("8 at once, 512 KB", () => lanes(url, n, 512 << 10, 8)); await w("8 at once, 512 KB, range in the address", () => lanes(url, n, 512 << 10, 8, true)) }
fs.writeFileSync("result.txt", out.join("\n"));
