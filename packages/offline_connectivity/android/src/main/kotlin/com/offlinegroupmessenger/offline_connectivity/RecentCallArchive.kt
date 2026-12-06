package com.offlinegroupmessenger.offline_connectivity

internal object RecentCallArchive {
    private const val LIMIT = 100
    private val outcomes = setOf("completed", "missed", "noAnswer", "declined", "cancelled", "busy", "failed")

    fun merge(saved: Map<String, Any?>?, additions: List<Map<String, Any>>): List<Map<*, *>> {
        val previous = if (saved == null) emptyList<Any?>() else {
            require(saved["v"] == 1L)
            saved["calls"] as List<*>
        }
        require(previous.size <= LIMIT && additions.size <= LIMIT)
        val rows = (additions.asReversed() + previous).map { raw ->
            val row = raw as Map<*, *>
            require(row.keys == setOf("id", "contactId", "name", "outgoing", "startedAt", "outcome", "durationSeconds"))
            require(row["id"] is String && row["contactId"] is String && row["name"] is String)
            require(row["outgoing"] is Boolean && row["outcome"] in outcomes)
            require(row["startedAt"] is Number && (row["durationSeconds"] as Number).toLong() >= 0)
            row
        }
        return rows.distinctBy { it["contactId"] to it["id"] }.take(LIMIT)
    }
}
