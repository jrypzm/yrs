// Diver. Hold the name at the top: it measures the internet here and every way to YouTube, and copies what it found. For finding out why it is slow.
package com.yrs.diver

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.net.wifi.WifiInfo
import android.os.Build
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong

object Speed {
    private fun f(d: Double) = String.format(Locale.US, "%.1f", d)
    /** Megabytes a second over `lines` lines for some seconds; or why not. */
    private fun pull(url: String, agent: String, road: Road?, lines: Int, secs: Double, piece: Long, size: Long): Pair<Double, String> {
        val u = Uri.parse(url); val n = AtomicLong(); val got = AtomicLong(); val stop = Stop(); var said = ""; val t = System.nanoTime(); val c = CountDownLatch(lines); var first = 0.0
        repeat(lines) { Tube.crew.execute { try {
            val l = Line(u.host!!, road, stop); val b = ByteArray(128 shl 10)
            while (true) { val from = (n.getAndIncrement() * piece) % maxOf(1, size - piece); val h = HashMap<String, String>(); h["User-Agent"] = agent; if (size > 0) h["Range"] = "bytes=$from-${from + piece - 1}"
                val a = l.ask("GET", u.encodedPath + "?" + u.encodedQuery, h); if (first == 0.0) first = (System.nanoTime() - t) / 1e9; if (a.code !in 200..206) { said = "${a.code}"; break }; while (true) { val k = a.read(b, 0, b.size); if (k < 0) break; got.addAndGet(k.toLong()) }; if (!l.good) break }
        } catch (_: Gone) {} catch (e: Exception) { if (said.isEmpty()) said = e.message?.take(40) ?: e.toString().take(40) } finally { c.countDown() } } }
        c.await((secs * 1000).toLong(), TimeUnit.MILLISECONDS); val d = (System.nanoTime() - t) / 1e9; val g = got.get(); stop.now(); return g / 1048576.0 / d to "first ${String.format(Locale.US, "%.2f", first)} s${if (said.isEmpty()) "" else ", $said"}"
    }
    private fun net(c: Context): String {
        val m = c.getSystemService(ConnectivityManager::class.java); val k = m.getNetworkCapabilities(m.activeNetwork) ?: return "no network"; val p = m.getLinkProperties(m.activeNetwork)
        val w = if (Build.VERSION.SDK_INT >= 29) k.transportInfo as? WifiInfo else null
        return listOfNotNull(if (k.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) "Wi-Fi" else if (k.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)) "mobile" else "other", if (k.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) "VPN" else null, w?.let { "${it.linkSpeed} Mbit link, ${it.frequency} MHz, signal ${it.rssi}" }, "says ${k.linkDownstreamBandwidthKbps / 1000} Mbit",
            p?.linkAddresses?.count { it.address is java.net.Inet6Address && !it.address.isLinkLocalAddress }?.let { "$it IPv6" }, if (p?.isPrivateDnsActive == true) "private DNS" else null).joinToString(", ")
    }
    fun run(c: Context, say: (String) -> Unit): String {
        val o = StringBuilder("Diver ${c.packageManager.getPackageInfo(c.packageName, 0).versionName}, ${Build.MODEL}, Android ${Build.VERSION.RELEASE}\n${net(c)}\n"); var home = 0.0; var tube = 0.0
        say("Testing your internet"); for (n in listOf(1, 8)) { val (s, w) = pull("https://speed.cloudflare.com/__down?bytes=50000000", "Diver", null, n, 3.0, 0, 0); home = maxOf(home, s); o.append("internet, $n lines: ${f(s)} MB/s, $w\n") }
        say("Testing YouTube"); val id = Jobs.list.firstOrNull { it.state == State.DONE && it.song.id.length == 11 }?.song?.id ?: "dQw4w9WgXcQ"
        val all = ArrayList<Pair<String, Found>>()
        for (r in Road.values()) { val t = System.nanoTime(); try { Tube.forget(id); val g = Tube.ask(id, r); all.add((if (r == Road.FOUR) "4" else "6") to g); o.append("asked over $r: ${f((System.nanoTime() - t) / 1e9)} s, link for ${g.road}, advert ${maxOf(0, g.from - System.currentTimeMillis())} ms\n") } catch (e: Exception) { o.append("asked over $r: ${e.message?.take(60)}\n") } }
        for ((k, g) in all) { val v = g.films.filter { it.size > 12 shl 20 }.minByOrNull { it.size } ?: g.films.maxByOrNull { it.size } ?: g.aac!!; val u = Uri.parse(v.url); val mn = u.getQueryParameter("mn")?.split(',') ?: emptyList()
            val second = if (mn.size > 1) u.buildUpon().encodedAuthority("rr${u.getQueryParameter("fvip") ?: "1"}---${mn[1]}.googlevideo.com").build().toString() else null
            for ((name, url) in listOf("first server ${u.host?.substringBefore('.')}" to v.url, "second server ${mn.getOrNull(1)}" to second)) if (url != null) for (n in listOf(1, 8)) { val (s, w) = pull(url, g.agent, g.road, n, 2.5, 2L shl 20, v.size); tube = maxOf(tube, s); o.append("$k $name, $n lines: ${f(s)} MB/s, $w\n") }
            if (Build.VERSION.SDK_INT >= 34) o.append("$k over QUIC: ${try { quic(c, v.url, g.agent, minOf(v.size, 8L shl 20)) } catch (e: Throwable) { e.toString().take(60) }}\n") }
        o.append("downloads:\n"); for (l in Jobs.told()) o.append(l).append('\n')
        say("Your internet ${f(home)} MB/s, YouTube ${f(tube)} MB/s. Copied, paste it to Claude"); return o.toString()
    }
    /** The same through Android's own QUIC, the way YouTube's app does it. */
    @android.annotation.TargetApi(34)
    private fun quic(c: Context, url: String, agent: String, n: Long): String {
        val e = android.net.http.HttpEngine.Builder(c).setEnableQuic(true).setEnableHttp2(true).apply { addQuicHint(Uri.parse(url).host!!, 443, 443) }.build(); val x = Executors.newSingleThreadExecutor(); val l = CountDownLatch(1); var said = ""; var got = 0L; val t = System.nanoTime(); var first = 0.0
        val r = e.newUrlRequestBuilder(url, x, object : android.net.http.UrlRequest.Callback {
            override fun onRedirectReceived(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo, u: String) = r.followRedirect()
            override fun onResponseStarted(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo) { first = (System.nanoTime() - t) / 1e9; said = "${i.httpStatusCode} ${i.negotiatedProtocol}"; r.read(java.nio.ByteBuffer.allocateDirect(256 shl 10)) }
            override fun onReadCompleted(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo, b: java.nio.ByteBuffer) { got += b.position(); b.clear(); r.read(b) }
            override fun onSucceeded(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo) = l.countDown()
            override fun onFailed(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo?, z: android.net.http.HttpException) { said += " " + z.message?.take(60); l.countDown() }
            override fun onCanceled(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo?) = l.countDown()
        }).addHeader("User-Agent", agent).addHeader("Range", "bytes=0-${n - 1}").build()
        r.start(); if (!l.await(5, TimeUnit.SECONDS)) r.cancel(); val d = (System.nanoTime() - t) / 1e9; Tube.crew.execute { try { l.await(2, TimeUnit.SECONDS); e.shutdown() } catch (_: Exception) {}; x.shutdown() }; return "${f(got / 1048576.0 / d)} MB/s, first ${String.format(Locale.US, "%.2f", first)} s, $said"
    }
}
