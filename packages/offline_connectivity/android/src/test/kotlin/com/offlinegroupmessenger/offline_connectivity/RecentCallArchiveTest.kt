package com.offlinegroupmessenger.offline_connectivity

import com.nimbusds.jose.util.JSONObjectUtils
import org.junit.Assert.*
import org.junit.Test

class RecentCallArchiveTest {
    private fun call(n: Int) = mapOf("id" to "call$n", "contactId" to "peer", "name" to "Ada",
        "outgoing" to true, "startedAt" to n.toLong(), "outcome" to "completed", "durationSeconds" to 12)

    @Test fun reloadRetainsDetailsAndRetriedWritesDoNotDuplicateCalls() {
        val batch = (0 until 100).map(::call)
        val rows = RecentCallArchive.merge(null, batch)
        val stored = JSONObjectUtils.parse(JSONObjectUtils.toJSONString(mapOf("v" to 1, "calls" to rows)))
        val updated = RecentCallArchive.merge(stored, listOf(call(99), call(100)))
        assertEquals(100, updated.size)
        assertEquals((100 downTo 1).map { "call$it" }, updated.map { it["id"] })
        val read = RecentCallArchive.merge(stored, emptyList())
        assertEquals("Ada", read.first()["name"])
        assertEquals(12L, read.first()["durationSeconds"])
    }

    @Test fun unsupportedArchiveCannotBeReplacedByANewCall() {
        assertThrows(Exception::class.java) {
            RecentCallArchive.merge(mapOf("v" to 2L, "calls" to emptyList<Any>()), listOf(call(1)))
        }
    }
}
