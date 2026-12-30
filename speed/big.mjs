// Only a measurement: how does YouTube hand out a large file, and what is the fastest way to take it? Nothing is kept.
import https from "https";
const ms = () => performance.now(), say = s => console.log(s);
const UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";
const sw = await (await fetch("https://www.youtube.com/sw.js_data", { headers: { "User-Agent": UA } })).text(), visitor = decodeURIComponent(sw.match(/"(Cg[\w%-]{20,})"/)?.[1] || "");
async function player(id) { const r = await fetch("https://www.youtube.com/youtubei/v1/player?prettyPrint=false", { method: "POST", headers: { "Content-Type": "application/json", "X-YouTube-Client-Name": "101", "X-YouTube-Client-Version": "1.02", "User-Agent": UA, "X-Goog-Visitor-Id": visitor, Origin: "https://www.youtube.com" }, body: JSON.stringify({ context: { client: { clientName: "VISIONOS", clientVersion: "1.02", hl: "en", gl: "US", visitorData: visitor, deviceMake: "Apple", deviceModel: "RealityDevice17,1", osName: "visionOS", osVersion: "26.5.23O471" } }, videoId: id, contentCheckOk: true, racyCheckOk: true }) }); return r.json() }
// one line, as Diver does it; tells when the first byte came and how fast it went, and gives up after some seconds
function take(u, head, agent, stop = 9000) { return new Promise((ok) => { const t = ms(); let n = 0, first = 0, over = false; const end = (w) => { if (over) return; over = true; clearTimeout(k); q.destroy(); ok({ n, first, t: ms() - t, w }) }; const q = https.get(u, { headers: { "User-Agent": UA, ...head }, agent }, r => { if (r.statusCode >= 300) { end(r.statusCode); return } r.on("data", d => { if (!first) first = ms() - t; n += d.length }); r.on("end", () => { end(r.statusCode); }) }); q.on("error", e => end(e.code)); const k = setTimeout(() => end("stopped"), stop); }) }
const show = (name, r) => say(`  ${name}: ${(r.n / 1048576).toFixed(1)} MB in ${(r.t / 1000).toFixed(2)} s = ${(r.n / 1048576 / (r.t / 1000)).toFixed(2)} MB/s, first byte ${Math.round(r.first)} ms, ${r.w}`);
async function lanes(u, size, chunk, k, param, keep) { const t = ms(), parts = []; for (let s = 0; s < size; s += chunk) parts.push([s, Math.min(s + chunk, size) - 1]); let i = 0, n = 0, bad = {}; const ags = Array.from({ length: k }, () => new https.Agent({ keepAlive: keep, maxSockets: 1 }));
  await Promise.all(ags.map(async (a) => { while (i < parts.length && ms() - t < 25000) { const [x, y] = parts[i++]; const r = param ? await take(`${u}&range=${x}-${y}`, {}, a) : await take(u, { Range: `bytes=${x}-${y}` }, a); n += r.n; if (r.n !== y - x + 1) bad[r.w] = (bad[r.w] || 0) + 1 } })); ags.forEach(a => a.destroy()); return { n, t: ms() - t, first: 0, w: JSON.stringify(bad) } }
const ids = ["dQw4w9WgXcQ", "jNQXAC9IVRw", "n61ULEU7CO0", "lTRiuFIWV54", "5qap5aO4i9A", "HuFYqnbVbzY", "1ZYbU82GVz4", "2OEL4P1Rz04", "hHW1oY26kxQ", "WPni755-Krg", "y6120QOlsfU", "L_jWHffIx5E"];
for (const id of ids) { const j = await player(id), a = (j.streamingData?.adaptiveFormats || []).filter(f => f.url); say(`${id}: ${j.playabilityStatus?.status} ${j.videoDetails?.lengthSeconds || ""} s ${(j.videoDetails?.title || j.playabilityStatus?.reason || "").slice(0, 50)}`); const au = a.find(f => f.itag === 140);
  if (au) say(`  sound ${(au.contentLength / 1048576).toFixed(1)} MB`);
  if (!a.length) continue;
  // the largest file of it that isn't gigantic stands in for a long recording
  const f = a.filter(f => +f.contentLength > 30e6 && +f.contentLength < 400e6).sort((x, y) => x.contentLength - y.contentLength)[0]; if (!f) continue; const u = f.url, size = +f.contentLength; say(`  file ${f.itag} ${(size / 1048576).toFixed(1)} MB`);
  for (const mb of [2, 9, 10, 11, 16, 30]) if (mb << 20 < size) show(`one line, asked for ${mb} MB`, await take(u, { Range: `bytes=0-${(mb << 20) - 1}` }));
  show("one line, asked for all of it (Diver now)", await take(u, { Range: `bytes=0-${size - 1}` }));
  show("one line, all of it, range in the address", await take(`${u}&range=0-${size - 1}`, {}));
  const part = Math.min(size, 60 << 20);
  for (const [c, k, p, kp] of [[10, 1, 0, 1], [9, 1, 1, 1], [9, 4, 0, 1], [4, 4, 0, 1], [4, 6, 0, 1], [4, 6, 1, 1], [2, 6, 0, 1], [2, 8, 0, 1], [1, 8, 0, 1], [1, 12, 0, 1], [2, 16, 0, 1]]) show(`${k} lines, ${c} MB each${p ? ", range in the address" : ""}`, await lanes(u, part, c << 20, k, p, !!kp));
  // a song's size
  const s = 3.4 * 1048576 | 0; for (let round = 0; round < 3; round++) for (const [c, k] of [[4096, 1], [1200, 3], [900, 4], [600, 6]]) show(`   a song, ${k} lines`, await lanes(u, s, c << 10, k, 0, false));
}
