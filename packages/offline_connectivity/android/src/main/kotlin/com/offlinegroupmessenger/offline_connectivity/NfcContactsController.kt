package com.offlinegroupmessenger.offline_connectivity

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.nfc.NfcAdapter
import android.nfc.cardemulation.CardEmulation
import android.nfc.tech.IsoDep
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import com.nimbusds.jose.util.JSONObjectUtils
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import kotlin.random.Random

internal class NfcContactsController(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private var switchRole: Runnable? = null
    private var activity: Activity? = null
    private var resumed = false
    @Volatile private var generation = 0
    @Volatile private var connection: IsoDep? = null
    @Volatile var pairing: ContactPairing? = null
        private set
    private var expiry: Runnable? = null
    private val adapter get() = NfcAdapter.getDefaultAdapter(context)
    fun attach(value: Activity) { activity = value; resumed = value.hasWindowFocus() }
    fun resume() { resumed = true }
    fun pause() { resumed = false; cancel() }
    fun detach() { pause(); activity = null }
    fun start(name: String, reader: Boolean?, result: MethodChannel.Result) {
        cancel()
        pairing = null
        val current = activity
        val nfc = adapter
        if (current == null || !resumed || nfc?.isEnabled != true) {
            result.error("nfc_unavailable", "Enable NFC and keep both phones unlocked.", null)
            return
        }
        val token = generation
        worker.execute {
            try {
                val book = ContactVault.open(context)
                val displayName = ContactBook.name(name)
                main.post {
                    if (token != generation || !resumed) {
                        result.error("cancelled", "Pairing cancelled", null)
                        return@post
                    }
                    try {
                        startSearch(current, nfc, book, displayName, reader, token)
                        result.success(null)
                    } catch (_: Exception) {
                        cancel()
                        result.error("nfc_unavailable", "Could not start NFC. Check that NFC is enabled and try again.", null)
                    }
                }
            } catch (_: Exception) {
                main.post { result.error("contacts_unavailable", "Could not open your contact identity.", null) }
            }
        }
    }

    private fun startSearch(current: Activity, nfc: NfcAdapter, book: ContactBook, name: String,
                            requestedReader: Boolean?, token: Int) {
        val deadline = SystemClock.elapsedRealtime() + 60_000
        val canHost = requestedReader != true &&
            context.packageManager.hasSystemFeature(PackageManager.FEATURE_NFC_HOST_CARD_EMULATION) &&
            runCatching { CardEmulation.getInstance(nfc).setPreferredService(current,
                ComponentName(context, NfcContactService::class.java)) }.getOrDefault(false)
        check(requestedReader != false || canHost)
        var reader = requestedReader ?: (!canHost || Random.nextBoolean())

        fun enterRole() {
            val attempt = ContactPairing(book, name, reader)
            pairing = attempt
            if (reader) {
                NfcContactSession.host = null
                nfc.enableReaderMode(current, { tag ->
                    val link = IsoDep.get(tag)
                    if (link != null && generation == token && attempt.claimTap()) {
                        worker.execute { readContact(link, attempt, token, deadline) }
                    }
                }, NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK, null)
            } else {
                NfcContactSession.expires = deadline
                NfcContactSession.host = attempt
                nfc.disableReaderMode(current)
            }
        }
        enterRole()
        if (requestedReader == null && canHost) {
            // Different dwell times break symmetry even when both people start together.
            val rotation = object : Runnable {
                override fun run() {
                    if (generation != token || SystemClock.elapsedRealtime() >= deadline) return
                    if (pairing?.retireIdleRole() == true) {
                        reader = !reader
                        try {
                            enterRole()
                        } catch (_: Exception) {
                            cancel("NFC stopped. Check that it is enabled and try again.")
                            return
                        }
                    }
                    main.postDelayed(this, Random.nextLong(1200, 2500))
                }
            }
            switchRole = rotation
            main.postDelayed(rotation, Random.nextLong(1200, 2500))
        }
        expiry = Runnable {
            if (generation == token) {
                pairing?.endTap("Could not finish the tap. Check that both phones have Add contact open and try again.")
                releaseNfc()
            }
        }.also { main.postDelayed(it, 60_000) }
    }

    private fun readContact(link: IsoDep, attempt: ContactPairing, token: Int, deadline: Long) {
        var selected = false
        try {
            connection = link
            check(generation == token && SystemClock.elapsedRealtime() < deadline)
            link.connect()
            link.timeout = 3000
            fun transceive(command: ByteArray): ByteArray {
                check(generation == token && SystemClock.elapsedRealtime() < deadline)
                return link.transceive(command)
            }
            selected = transceive(ContactApdu.SELECT).contentEquals(byteArrayOf(0x90.toByte(), 0))
            if (!selected) return
            fun exchange(message: Map<String, Any?>): Map<String, Any?> = JSONObjectUtils.parse(
                ContactApdu.request(JSONObjectUtils.toJSONString(message).toByteArray(Charsets.UTF_8), ::transceive)
                    .toString(Charsets.UTF_8))
            val reveal = attempt.reveal(exchange(attempt.hello()))
            attempt.finishReader(exchange(reveal))
        } catch (_: Exception) {
            if (selected && generation == token) attempt.endTap("Tap ended early. Try again on both phones and check that both use the latest SkyChat.")
        } finally {
            try { link.close() } catch (_: Exception) {}
            if (connection === link) connection = null
            if (!selected) attempt.releaseUnselectedTap()
        }
    }
    fun cancel(reason: String? = null) {
        generation++
        expiry?.let(main::removeCallbacks); expiry = null
        pairing?.stop(reason)
        releaseNfc()
    }
    private fun releaseNfc() {
        switchRole?.let(main::removeCallbacks); switchRole = null
        NfcContactSession.host = null; NfcContactSession.expires = 0
        try { connection?.close() } catch (_: Exception) {}; connection = null
        try { activity?.let { adapter?.disableReaderMode(it) } } catch (_: Exception) {}
        try { activity?.let { adapter?.let { a -> CardEmulation.getInstance(a).unsetPreferredService(it) } } } catch (_: Exception) {}
    }
    fun close() { detach(); worker.shutdownNow() }
}
