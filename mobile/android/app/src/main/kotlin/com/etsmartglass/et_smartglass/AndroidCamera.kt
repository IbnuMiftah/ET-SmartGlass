package com.etsmartglass.et_smartglass

import android.app.Activity
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.security.NetworkSecurityPolicy
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.URL
import java.util.concurrent.Executors

// Uses legacy NSD discovery/single-service resolution and allNetworks to cover supported Android versions.
internal class AndroidCamera(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val main = Handler(Looper.getMainLooper())
    private val connectivity = activity.getSystemService(ConnectivityManager::class.java)
    private val nsd = activity.getSystemService(NsdManager::class.java)
    private val methods = MethodChannel(messenger, "et_smartglass/android_camera")
    private val events = EventChannel(messenger, "et_smartglass/camera_wifi")
    private val executor = Executors.newSingleThreadExecutor()
    private val found = linkedMapOf<String, NsdServiceInfo>()
    private var discovery: NsdManager.DiscoveryListener? = null
    private var discoveryResult: MethodChannel.Result? = null
    private var wifiHandles = emptySet<Long>()
    private var wifiRevision = 0L
    private var wifiCallback: ConnectivityManager.NetworkCallback? = null

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "discover" -> discover(call.argument<String>("type").orEmpty(), result)
            "cancelDiscovery" -> { finishDiscovery(); result.success(null) }
            "resolve" -> resolve(call.argument<String>("name").orEmpty(), result)
            "joinWifi" -> {
                try {
                    activity.startActivity(Intent(
                        if (Build.VERSION.SDK_INT >= 29) Settings.Panel.ACTION_WIFI
                        else Settings.ACTION_WIFI_SETTINGS,
                    ))
                    result.success(null)
                } catch (_: RuntimeException) {
                    result.error("wifi_panel", "Android Wi-Fi settings are unavailable.", null)
                }
            }
            "capture" -> {
                val endpoint = call.argument<String>("url").orEmpty()
                val timeout = call.argument<Number>("timeoutMs")?.toInt() ?: 8000
                executor.execute {
                    try {
                        val bytes = capture(endpoint, timeout)
                        main.post { result.success(bytes) }
                    } catch (failure: IOException) {
                        val code = if (failure is java.net.SocketTimeoutException) "camera_timeout" else "camera_io"
                        main.post { result.error(code, "The camera request could not be completed.", null) }
                    } catch (_: RuntimeException) {
                        main.post { result.error("camera_io", "The camera request could not be completed.", null) }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun discover(type: String, result: MethodChannel.Result) {
        if (!Regex("^_[A-Za-z0-9-]{1,15}\\._tcp\\.?$").matches(type)) {
            result.error("service_type", "Enter a DNS-SD TCP service type.", null)
            return
        }
        finishDiscovery()
        found.clear()
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) = Unit
            override fun onDiscoveryStopped(serviceType: String) = Unit
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                main.post { if (discovery === this) finishDiscovery(failed = true) }
            }
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) = Unit
            override fun onServiceFound(info: NsdServiceInfo) {
                main.post { if (discovery === this && found.size < 40) found[info.serviceName] = info }
            }
            override fun onServiceLost(info: NsdServiceInfo) {
                main.post { if (discovery === this) found.remove(info.serviceName) }
            }
        }
        discovery = listener
        discoveryResult = result
        try {
            nsd.discoverServices(type.trimEnd('.') + ".", NsdManager.PROTOCOL_DNS_SD, listener)
            main.postDelayed({ if (discovery === listener) finishDiscovery() }, 4500L)
        } catch (_: RuntimeException) {
            finishDiscovery(failed = true)
        }
    }

    private fun finishDiscovery(failed: Boolean = false) {
        val listener = discovery ?: return
        val result = discoveryResult ?: return
        discovery = null
        discoveryResult = null
        try { nsd.stopServiceDiscovery(listener) } catch (_: RuntimeException) { }
        if (failed) result.error("discovery_failed", "Local service discovery failed.", null)
        else result.success(found.keys.toList())
    }

    private fun resolve(name: String, result: MethodChannel.Result) {
        val service = found[name]
        if (service == null) {
            result.error("service_missing", "Search again for the selected service.", null)
            return
        }
        var done = false
        fun finish(value: Map<String, Any>? = null) {
            if (done) return
            done = true
            if (value == null) result.error("resolve_failed", "The service has no reachable local IPv4 address.", null)
            else result.success(value)
        }
        try {
            nsd.resolveService(service, object : NsdManager.ResolveListener {
                override fun onResolveFailed(info: NsdServiceInfo, code: Int) {
                    main.post { finish() }
                }
                override fun onServiceResolved(info: NsdServiceInfo) {
                    main.post {
                        val addresses = if (Build.VERSION.SDK_INT >= 34) info.hostAddresses
                            else listOfNotNull(info.host)
                        val address = addresses.firstOrNull { localIpv4(it.hostAddress.orEmpty()) }
                        if (address == null || info.port !in 1..65535) finish()
                        else finish(mapOf("address" to address.hostAddress!!, "port" to info.port))
                    }
                }
            })
            main.postDelayed({ finish() }, 5000L)
        } catch (_: RuntimeException) {
            finish()
        }
    }

    private fun localIpv4(host: String): Boolean {
        val pieces = host.split(".")
        if (pieces.size != 4 || pieces.any { it.isEmpty() || it.any { ch -> ch !in '0'..'9' } }) return false
        val numbers = pieces.mapNotNull { it.toIntOrNull() }
        if (numbers.size != 4 || numbers.any { it !in 0..255 }) return false
        val (first, second) = numbers
        return first == 10 || first == 127 || (first == 192 && second == 168) ||
            (first == 172 && second in 16..31) || (first == 169 && second == 254)
    }

    private fun wifiNetworks(): List<Network> = connectivity.allNetworks.filter {
        connectivity.getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
    }

    private fun capture(endpoint: String, timeout: Int): ByteArray {
        val url = URL(endpoint)
        if (timeout !in 1000..60000 || url.protocol !in listOf("http", "https") ||
            !localIpv4(url.host) || url.userInfo != null || url.query != null || url.ref != null ||
            url.port == 0 || url.port > 65535
        ) throw IOException("Invalid request.")
        val policy = NetworkSecurityPolicy.getInstance()
        if (url.protocol == "http" && !(if (Build.VERSION.SDK_INT >= 24)
                policy.isCleartextTrafficPermitted(url.host) else policy.isCleartextTrafficPermitted)
        ) throw IOException("Cleartext denied.")

        val address = InetAddress.getByName(url.host)
        val network = wifiNetworks().firstOrNull { wifi ->
            connectivity.getLinkProperties(wifi)?.routes?.any { !it.isDefaultRoute && it.matches(address) } == true
        }
        val client = when {
            address.isLoopbackAddress -> url.openConnection(java.net.Proxy.NO_PROXY)
            network != null -> network.openConnection(url, java.net.Proxy.NO_PROXY)
            else -> throw IOException("No Wi-Fi route.")
        } as HttpURLConnection

        val deadline = SystemClock.elapsedRealtime() + timeout
        fun remaining(): Int {
            val millis = deadline - SystemClock.elapsedRealtime()
            if (millis <= 0) throw java.net.SocketTimeoutException()
            return millis.toInt()
        }
        try {
            client.instanceFollowRedirects = false
            client.useCaches = false
            client.connectTimeout = remaining()
            client.readTimeout = remaining()
            client.setRequestProperty("Accept", "image/jpeg, image/png, image/webp")
            client.setRequestProperty("Cache-Control", "no-cache, no-store")
            val max = 5 * 1024 * 1024
            if (client.responseCode != 200 || client.contentLength > max) throw IOException("Invalid response.")
            val bytes = ByteArrayOutputStream()
            client.inputStream.use { input ->
                val buffer = ByteArray(8192)
                while (true) {
                    client.readTimeout = remaining()
                    val count = input.read(buffer)
                    if (count == -1) break
                    if (bytes.size() + count > max) throw IOException("Image too large.")
                    bytes.write(buffer, 0, count)
                }
            }
            return bytes.toByteArray()
        } finally {
            client.disconnect()
        }
    }

    private fun emitWifi(callback: ConnectivityManager.NetworkCallback, sink: EventChannel.EventSink) {
        main.post {
            if (wifiCallback !== callback) return@post
            val current = wifiNetworks().map { it.networkHandle }.toSet()
            if (current != wifiHandles) {
                wifiHandles = current
                wifiRevision++
            }
            sink.success(mapOf("available" to current.isNotEmpty(), "revision" to wifiRevision))
        }
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        onCancel(null)
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) = emitWifi(this, sink)
            override fun onLost(network: Network) = emitWifi(this, sink)
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) = emitWifi(this, sink)
        }
        wifiCallback = callback
        try {
            connectivity.registerNetworkCallback(
                NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI).build(),
                callback,
            )
            emitWifi(callback, sink)
        } catch (_: RuntimeException) {
            wifiCallback = null
            sink.error("wifi_status", "Wi-Fi status is unavailable.", null)
        }
    }

    override fun onCancel(arguments: Any?) {
        val callback = wifiCallback ?: return
        wifiCallback = null
        try { connectivity.unregisterNetworkCallback(callback) } catch (_: RuntimeException) { }
    }

    fun close() {
        finishDiscovery()
        onCancel(null)
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        executor.shutdownNow()
    }
}
