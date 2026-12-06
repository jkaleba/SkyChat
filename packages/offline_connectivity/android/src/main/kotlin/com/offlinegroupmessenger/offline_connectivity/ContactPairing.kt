package com.offlinegroupmessenger.offline_connectivity

import com.nimbusds.jose.util.JSONObjectUtils

/** One foreground tap. Each phone decides independently whether to keep the proven key. */
internal class ContactPairing(private val book: ContactBook, name: String, private val reader: Boolean) {
    private val local = mapOf("key" to book.crypto.key, "name" to ContactBook.name(name), "nonce" to ContactCrypto.nonce())
    private var commitment: String? = null
    private var remote: Map<String, String>? = null
    private var transcript: String? = null
    private var state = "waiting"
    private var problem: String? = null
    private var tapClaimed = false

    // Discovery callbacks race with the main-thread timer that switches NFC roles.
    @Synchronized fun claimTap(): Boolean {
        if (state != "waiting" || tapClaimed) return false
        tapClaimed = true
        return true
    }

    @Synchronized fun retireIdleRole(): Boolean {
        if (state != "waiting" || tapClaimed) return false
        stop()
        return true
    }

    @Synchronized fun releaseUnselectedTap() {
        if (state == "waiting" && commitment == null && remote == null) tapClaimed = false
    }

    @Synchronized fun status(): Map<String, Any?> = mapOf(
        "state" to if (state == "sending") "waiting" else state, "name" to remote?.get("name"), "error" to problem,
        "attempt" to transcript, "code" to transcript?.takeIf { state == "confirm" }?.let(::comparisonWords)
    )

    @Synchronized fun stop(reason: String? = null) {
        if (state == "verified" || state == "stopped") return
        state = "stopped"
        problem = reason
    }

    @Synchronized fun endTap(reason: String) {
        if (state == "waiting" || state == "sending") stop(reason)
    }

    @Synchronized fun interruptedHostTap() {
        if (commitment != null) endTap("The tap ended early. Try again on both phones.")
        else releaseUnselectedTap()
    }

    private fun digest(fields: List<String>): String = ContactCrypto.hash(
        JSONObjectUtils.toJSONString(mapOf("fields" to fields)).toByteArray(Charsets.UTF_8)
    )

    private fun identityFields(identity: Map<String, String>) =
        listOf(identity.getValue("key"), identity.getValue("name"), identity.getValue("nonce"))

    private fun commit(identity: Map<String, String>) = digest(listOf("ogm-nfc-reader-commit-v2") + identityFields(identity))

    private fun parsePeer(raw: Any?): Map<String, String> {
        require(raw is Map<*, *> && raw.keys == setOf("key", "name", "nonce"))
        val peer = raw.map { (key, value) -> (key as String) to (value as String) }.toMap()
        require(ContactCrypto.decode(peer.getValue("nonce")).size == 32)
        require(ContactBook.name(peer.getValue("name")) == peer["name"])
        val id = ContactCrypto.fingerprint(peer.getValue("key"))
        require(id != book.crypto.id && book.entry(id)?.get("state") != "blocked")
        return peer
    }

    private fun bind(peer: Map<String, String>) {
        check(remote == null)
        remote = peer
        val first = identityFields(if (reader) local else peer)
        val second = identityFields(if (reader) peer else local)
        transcript = digest(listOf("ogm-nfc-contact-v2") + first + second)
    }

    private fun proof(role: String) = mapOf("kind" to "proof", "transcript" to requireNotNull(transcript), "role" to role)
    private fun verify(token: Any?, role: String) {
        require(ContactCrypto.verify(token as String, remote!!.getValue("key")) == proof(role))
    }

    @Synchronized fun hello(): Map<String, Any?> {
        check(reader && state == "waiting" && remote == null)
        return mapOf("type" to "commit-v2", "commitment" to commit(local))
    }

    @Synchronized fun reveal(message: Map<String, Any?>): Map<String, Any?> {
        check(reader && state == "waiting")
        require(message["type"] == "identity-v2")
        bind(parsePeer(message["identity"]))
        return mapOf("type" to "reveal-v2", "identity" to local, "proof" to book.crypto.sign(proof("reader")))
    }

    @Synchronized fun finishReader(message: Map<String, Any?>) {
        check(reader && state == "waiting")
        require(message["type"] == "proof-v2")
        verify(message["proof"], "host")
        state = "confirm"
    }

    @Synchronized fun handle(message: Map<String, Any?>): Map<String, Any?> {
        check(!reader && state == "waiting")
        return when (message["type"]) {
            "commit-v2" -> {
                check(commitment == null)
                val value = message["commitment"] as String
                require(value.matches(Regex("[a-f0-9]{64}")))
                commitment = value
                mapOf("type" to "identity-v2", "identity" to local)
            }
            "reveal-v2" -> {
                val peer = parsePeer(message["identity"])
                require(commit(peer) == commitment)
                bind(peer)
                verify(message["proof"], "reader")
                val signed = book.crypto.sign(proof("host"))
                state = "sending"
                mapOf("type" to "proof-v2", "proof" to signed)
            }
            else -> {
                stop("Update SkyChat on both phones, then try again.")
                error("Unsupported contact exchange")
            }
        }
    }

    @Synchronized fun responseRead() {
        if (state == "sending") state = "confirm"
    }

    @Synchronized fun approve(attempt: String) {
        check(state == "confirm" && attempt == transcript)
        val peer = requireNotNull(remote)
        book.saveVerified(peer.getValue("key"), peer.getValue("name"))
        state = "verified"
    }

    companion object {
        // Wire-format order. Four 6-bit indexes from the committed, signed transcript.
        private val words = """
            apple apron arrow atlas badge bagel barn beach
            bell berry bird boat book boot bowl bread
            brush cabin cake camel candle carrot chair cherry
            cloud clover coat coral crane crown cup daisy
            drum duck eagle fern fish flag flute fork
            frog glass grape harp hat kite lake lamp
            leaf lemon lion maple moon nest olive otter
            panda peach pear pine plum shell star tent
        """.trim().split(Regex("\\s+"))

        private fun comparisonWords(hash: String): String {
            val bits = hash.take(6).toInt(16)
            return listOf(18, 12, 6, 0).joinToString(" · ") { words[(bits ushr it) and 63] }
        }
    }
}
