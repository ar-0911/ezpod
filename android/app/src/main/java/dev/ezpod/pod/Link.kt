package dev.ezpod.pod

import android.content.Context
import android.net.Uri
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.util.Log
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** The Mac's Wi-Fi pairing: address, port, token and name, kept in shared preferences. */
data class Pairing(val host: String, val port: Int, val token: String, val name: String) {
    val base get() = "http://$host:$port"
    val pageUrl get() = "$base/?token=${Uri.encode(token)}"

    companion object {
        /** Parses `ezpod://pair?host=…&port=…&token=…&name=…`. */
        fun parse(link: String?): Pairing? {
            val u = link?.let(Uri::parse) ?: return null
            if (u.scheme != "ezpod" || u.host != "pair") return null
            val host = u.getQueryParameter("host")?.takeIf { it.isNotBlank() } ?: return null
            val token = u.getQueryParameter("token")?.takeIf { it.isNotBlank() } ?: return null
            return Pairing(host, u.getQueryParameter("port")?.toIntOrNull() ?: 8765, token, u.getQueryParameter("name") ?: "Mac")
        }

        fun load(ctx: Context): Pairing? {
            val p = ctx.getSharedPreferences("pod", Context.MODE_PRIVATE)
            val host = p.getString("host", null) ?: return null
            val token = p.getString("token", null) ?: return null
            return Pairing(host, p.getInt("port", 8765), token, p.getString("name", "Mac") ?: "Mac")
        }
    }

    fun save(ctx: Context) {
        ctx.getSharedPreferences("pod", Context.MODE_PRIVATE).edit()
            .putString("host", host).putInt("port", port).putString("token", token).putString("name", name).apply()
    }
}

object Link {
    const val USB = "http://localhost:8765"

    /** True when the agent answers at [base] within ~1.5 s. */
    fun reachable(base: String): Boolean = try {
        val c = URL("$base/").openConnection() as HttpURLConnection
        c.connectTimeout = 1500; c.readTimeout = 1500
        val ok = c.responseCode in 200..399
        c.disconnect(); ok
    } catch (_: Exception) { false }

    /**
     * Finds the Mac's current address over Bonjour (`_ezpod._tcp`), in case its IP changed since pairing.
     * Prefers the service with the paired Mac's name. Blocks up to [timeoutMs]; call off the main thread.
     */
    @Suppress("DEPRECATION")
    fun discover(ctx: Context, name: String, timeoutMs: Long = 4000): Pair<String, Int>? {
        val nsd = ctx.getSystemService(NsdManager::class.java) ?: return null
        val found = CountDownLatch(1)
        var result: Pair<String, Int>? = null
        val listener = object : NsdManager.DiscoveryListener {
            override fun onServiceFound(info: NsdServiceInfo) {
                if (result != null) return
                if (info.serviceName != name && !info.serviceName.startsWith(name)) return
                nsd.resolveService(info, object : NsdManager.ResolveListener {
                    override fun onServiceResolved(r: NsdServiceInfo) {
                        val host = r.host?.hostAddress ?: return
                        if (host.contains(':')) return // IPv4 only
                        result = host to r.port
                        found.countDown()
                    }
                    override fun onResolveFailed(r: NsdServiceInfo, code: Int) {}
                })
            }
            override fun onServiceLost(info: NsdServiceInfo) {}
            override fun onDiscoveryStarted(type: String) {}
            override fun onDiscoveryStopped(type: String) {}
            override fun onStartDiscoveryFailed(type: String, code: Int) { found.countDown() }
            override fun onStopDiscoveryFailed(type: String, code: Int) {}
        }
        return try {
            nsd.discoverServices("_ezpod._tcp", NsdManager.PROTOCOL_DNS_SD, listener)
            found.await(timeoutMs, TimeUnit.MILLISECONDS)
            result
        } catch (e: Exception) {
            Log.w(MainActivity.TAG, "discovery: ${e.message}"); null
        } finally {
            try { nsd.stopServiceDiscovery(listener) } catch (_: Exception) {}
        }
    }
}
