package com.offlinegroupmessenger.offline_connectivity

import org.junit.Assert.*
import org.junit.Test

class ContactPairingTest {
    private val a = testCrypto()
    private val b = testCrypto()
    private val ab = ContactBook(a, null) {}
    private val bb = ContactBook(b, null) {}
    private val reader = ContactPairing(ab, "Alice", true)
    private val host = ContactPairing(bb, "Bob", false)

    private fun tap() {
        assertTrue(reader.claimTap())
        assertTrue(host.claimTap())
        assertFalse(reader.retireIdleRole())
        assertFalse(host.retireIdleRole())
        val apdu = ContactApdu(host::responseRead) { request ->
            val incoming = com.nimbusds.jose.util.JSONObjectUtils.parse(request.toString(Charsets.UTF_8))
            com.nimbusds.jose.util.JSONObjectUtils.toJSONString(host.handle(incoming)).toByteArray(Charsets.UTF_8)
        }
        fun exchange(value: Map<String, Any?>): Map<String, Any?> {
            val bytes = com.nimbusds.jose.util.JSONObjectUtils.toJSONString(value).toByteArray(Charsets.UTF_8)
            return com.nimbusds.jose.util.JSONObjectUtils.parse(ContactApdu.request(bytes, apdu::respond).toString(Charsets.UTF_8))
        }
        apdu.respond(ContactApdu.SELECT)
        reader.finishReader(exchange(reader.reveal(exchange(reader.hello()))))
        apdu.reset()
        host.interruptedHostTap()
        reader.endTap("Expired")
        host.endTap("Expired")
    }

    private fun accept(session: ContactPairing) = session.approve(session.status()["attempt"] as String)

    @Test fun expiredRoleWindowRejectsLateDiscovery() {
        assertTrue(host.retireIdleRole())
        assertFalse(host.claimTap())
        assertNull(bb.entry(a.id))
    }

    @Test fun unrelatedTagOrEarlyDeselectAllowsDiscoveryToContinue() {
        assertTrue(reader.claimTap())
        assertFalse(reader.claimTap())
        reader.releaseUnselectedTap()
        assertTrue(reader.retireIdleRole())
        assertTrue(host.claimTap())
        host.interruptedHostTap()
        assertTrue(host.claimTap())
        assertNull(ab.entry(b.id))
        assertNull(bb.entry(a.id))
    }

    @Test fun tapThenSeparateAndAcceptIndependently() {
        tap()
        assertEquals("confirm", host.status()["state"])
        assertEquals("confirm", reader.status()["state"])
        val words = reader.status()["code"] as String
        assertEquals(4, Regex("[a-z]+").findAll(words).count())
        assertEquals(words, host.status()["code"])
        assertNull(ab.entry(b.id))
        assertNull(bb.entry(a.id))
        accept(host)
        assertEquals("verified", bb.entry(a.id)!!["state"])
        assertNull(ab.entry(b.id))
        accept(reader)
        assertEquals("verified", ab.entry(b.id)!!["state"])
    }

    @Test fun hostCanCancelAfterReaderSaves() {
        tap()
        accept(reader)
        host.stop()
        assertThrows(Exception::class.java) { accept(host) }
        assertNull(bb.entry(a.id))
        assertEquals("verified", ab.entry(b.id)!!["state"])
    }

    @Test fun hostCanSaveAfterReaderCancels() {
        tap()
        reader.stop()
        accept(host)
        assertThrows(Exception::class.java) { accept(reader) }
        assertNull(ab.entry(b.id))
        assertEquals("verified", bb.entry(a.id)!!["state"])
    }

    @Test fun partialTransferAndStaleApprovalsCannotSave() {
        val reply = host.handle(reader.reveal(host.handle(reader.hello())))
        assertEquals("waiting", host.status()["state"])
        host.interruptedHostTap()
        host.responseRead()
        assertEquals("stopped", host.status()["state"])
        assertThrows(Exception::class.java) { accept(host) }
        assertThrows(Exception::class.java) { accept(reader) }
        reader.finishReader(reply)
        assertThrows(Exception::class.java) { reader.approve("stale") }
        assertNull(ab.entry(b.id))
        assertNull(bb.entry(a.id))
    }

    @Test fun replacementOfCommitmentIdentityOrSignedProofIsRejected() {
        val hello = reader.hello()
        val offer = host.handle(hello)
        assertThrows(Exception::class.java) { host.handle(hello) }
        val reveal = reader.reveal(offer)
        val changed = (reveal["identity"] as Map<*, *>) + ("name" to "Mallory")
        assertThrows(Exception::class.java) { host.handle(reveal + ("identity" to changed)) }
        val oldProof = host.handle(reveal)
        val otherReader = ContactPairing(ab, "Alice", true)
        val otherHost = ContactPairing(bb, "Bob", false)
        val newReveal = otherReader.reveal(otherHost.handle(otherReader.hello()))
        assertThrows(Exception::class.java) { otherHost.handle(newReveal + ("proof" to reveal["proof"])) }
        assertThrows(Exception::class.java) { otherReader.finishReader(oldProof) }
        assertNull(ab.entry(b.id))
        assertNull(bb.entry(a.id))
    }

    @Test fun anOlderProtocolRequiresAnUpdate() {
        assertThrows(Exception::class.java) { host.handle(mapOf("type" to "hello")) }
        assertEquals("stopped", host.status()["state"])
        assertNull(bb.entry(a.id))
    }

    @Test fun apduBoundsAndChunkedRoundTrip() {
        val protocol = ContactApdu { it.reversedArray() }
        assertArrayEquals(byteArrayOf(0x90.toByte(), 0), protocol.respond(ContactApdu.SELECT))
        val data = ByteArray(8192) { it.toByte() }
        assertArrayEquals(data.reversedArray(), ContactApdu.request(data, protocol::respond))
        assertThrows(Exception::class.java) { ContactApdu.request(ByteArray(8193), protocol::respond) }
        protocol.reset()
        assertThrows(Exception::class.java) { ContactApdu.request(data, protocol::respond) }
        protocol.respond(ContactApdu.SELECT)
        assertArrayEquals(byteArrayOf(0x69, 0x85.toByte()), protocol.respond(byteArrayOf(0, 0x20, 0, 1, 1, 5)))
    }
}
