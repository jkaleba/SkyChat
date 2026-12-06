package com.offlinegroupmessenger.offline_connectivity

import org.junit.Assert.*
import org.junit.Test
import java.security.KeyPairGenerator
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec

internal fun testCrypto(): ContactCrypto {
    val pair = KeyPairGenerator.getInstance("EC").apply {
        initialize(ECGenParameterSpec("secp256r1"))
    }.generateKeyPair()
    return ContactCrypto(pair.public as ECPublicKey, pair.private)
}

class ContactBookTest {
    @Test fun callSignaturesRequirePinnedMutualTrustAndCorrectRecipient() {
        val a = testCrypto(); val b = testCrypto(); val c = testCrypto()
        val ab = ContactBook(a, null) {}; val bb = ContactBook(b, null) {}
        assertThrows(Exception::class.java) { ab.signCall(mapOf("to" to b.id)) }
        ab.saveVerified(b.key, "Bob")
        bb.saveVerified(a.key, "Alice")
        val token = ab.signCall(mapOf("to" to b.id, "kind" to "invite", "from" to c.id))
        assertEquals(a.id, bb.verifyCall(token)["from"])
        assertThrows(Exception::class.java) { bb.verifyCall(c.sign(mapOf("from" to a.id, "to" to b.id, "scope" to "ogm-call-v1"))) }
        assertThrows(Exception::class.java) { bb.verifyCall(a.sign(mapOf("from" to a.id, "to" to c.id, "scope" to "ogm-call-v1"))) }
        bb.block(a.id)
        assertThrows(Exception::class.java) { bb.verifyCall(token) }
    }
    @Test fun signaturesRejectSubstitutionTamperingAndAlgorithms() {
        val a = testCrypto(); val b = testCrypto()
        val signed = a.sign(mapOf("message" to "test"))
        assertEquals("test", ContactCrypto.verify(signed, a.key)["message"])
        assertThrows(Exception::class.java) { ContactCrypto.verify(signed, b.key) }
        val parts = signed.split('.').toMutableList()
        parts[1] = ContactCrypto.encode("{\"message\":\"changed\"}".toByteArray())
        assertThrows(Exception::class.java) { ContactCrypto.verify(parts.joinToString("."), a.key) }
        parts[0] = ContactCrypto.encode("{\"alg\":\"none\",\"typ\":\"ogm-contact-v1\"}".toByteArray())
        assertThrows(Exception::class.java) { ContactCrypto.verify(parts.joinToString("."), a.key) }
    }
    @Test fun olderPendingContactsRequireANewApprovalAndSavedNamesSurviveRestart() {
        val a = testCrypto(); val b = testCrypto()
        val old = mapOf("id" to b.id, "key" to b.key, "name" to "Bob", "state" to "pending",
            "approved" to true, "transcript" to "a".repeat(64))
        var saved = com.nimbusds.jose.util.JSONObjectUtils.toJSONString(
            mapOf("v" to 1, "identity" to a.key, "contacts" to listOf(old)))
        var book = ContactBook(a, saved) { saved = it }
        assertThrows(Exception::class.java) { book.signCall(mapOf("to" to b.id)) }
        book.saveVerified(b.key, "Bob")
        book = ContactBook(a, saved) { saved = it }
        book.saveVerified(b.key, "Different name")
        assertEquals("Bob", book.entry(b.id)!!["name"])
        assertEquals("verified", book.entry(b.id)!!["state"])
        assertThrows(Exception::class.java) { ContactBook(testCrypto(), saved) {} }
    }

    @Test fun blockingAndDeletingDoNotSilentlyRestoreTrust() {
        val a = testCrypto(); val b = testCrypto(); val book = ContactBook(a, null) {}
        book.saveVerified(b.key, "Bob"); book.block(b.id)
        assertThrows(Exception::class.java) { book.saveVerified(b.key, "Bob") }
        book.delete(b.id)
        assertNull(book.entry(b.id))
        assertThrows(Exception::class.java) { book.signCall(mapOf("to" to b.id)) }
        assertThrows(Exception::class.java) { book.saveVerified(a.key, "Self") }
    }

    @Test fun failedDurableWriteDoesNotPublishTrust() {
        val a = testCrypto(); val b = testCrypto()
        val book = ContactBook(a, null) { error("disk full") }
        assertThrows(Exception::class.java) { book.saveVerified(b.key, "Bob") }
        assertNull(book.entry(b.id))
    }
}
