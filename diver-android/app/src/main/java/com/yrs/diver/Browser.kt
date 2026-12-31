// Diver. The phone's own browser, for the few links that open nowhere else: it goes there, says where it arrived, and is gone. Nobody sees it.
package com.yrs.diver

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

object Browser {
    /** Android's own way of asking, without a page: only where the link leads. */
    @android.annotation.TargetApi(34)
    fun quick(c: Context, url: String): String? {
        val e = android.net.http.HttpEngine.Builder(c).build(); val x = Executors.newSingleThreadExecutor(); val l = CountDownLatch(1); var to: String? = null
        val r = e.newUrlRequestBuilder(url, x, object : android.net.http.UrlRequest.Callback {
            override fun onRedirectReceived(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo, u: String) { to = u; r.cancel(); l.countDown() }
            override fun onResponseStarted(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo) { r.cancel(); l.countDown() }
            override fun onReadCompleted(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo, b: java.nio.ByteBuffer) {}
            override fun onSucceeded(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo) = l.countDown()
            override fun onFailed(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo?, z: android.net.http.HttpException) = l.countDown()
            override fun onCanceled(r: android.net.http.UrlRequest, i: android.net.http.UrlResponseInfo?) = l.countDown()
        }).build()
        r.start(); l.await(4, TimeUnit.SECONDS); Tube.crew.execute { Thread.sleep(300); try { e.shutdown() } catch (_: Exception) {}; x.shutdown() }; return to
    }
    @android.annotation.SuppressLint("SetJavaScriptEnabled")
    fun open(c: Context, url: String, stop: Stop?, there: (String) -> Boolean): String? {
        val main = Handler(Looper.getMainLooper()); val l = CountDownLatch(1); var to: String? = null; var v: WebView? = null
        fun saw(u: String?) { if (u != null && to == null && there(u)) { to = u; l.countDown() } }
        main.post {
            try { val w = WebView(c); v = w; w.settings.javaScriptEnabled = true; w.settings.domStorageEnabled = true; w.settings.blockNetworkImage = true
                w.webViewClient = object : WebViewClient() {
                    override fun shouldOverrideUrlLoading(a: WebView, r: WebResourceRequest): Boolean { saw(r.url.toString()); return Uri.parse(r.url.toString()).scheme != "https" }
                    override fun onPageStarted(a: WebView, u: String?, i: android.graphics.Bitmap?) = saw(u)
                    override fun doUpdateVisitedHistory(a: WebView, u: String?, again: Boolean) = saw(u) }
                w.loadUrl(url) } catch (e: Exception) { android.util.Log.w("diver", "browser: $e"); l.countDown() }
        }
        val till = System.nanoTime() + 9_000_000_000; try { while (System.nanoTime() < till && !l.await(150, TimeUnit.MILLISECONDS)) stop?.check() } finally { main.post { v?.stopLoading(); v?.destroy() } }; return to
    }
}
