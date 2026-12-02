package com.bucktrail.android.store

import com.bucktrail.android.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL

interface ServerTimeFetcher {
    suspend fun fetchServerEpochSeconds(): Long?
}

class HttpServerTimeFetcher(
    private val baseUrl: String = BuildConfig.SUPABASE_URL,
    private val anonKey: String = BuildConfig.SUPABASE_ANON_KEY
) : ServerTimeFetcher {
    override suspend fun fetchServerEpochSeconds(): Long? = withContext(Dispatchers.IO) {
        if (baseUrl.isBlank()) return@withContext null
        runCatching {
            val conn = (URL("${baseUrl.trimEnd('/')}/auth/v1/health").openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 6_000
                readTimeout = 6_000
                setRequestProperty("apikey", anonKey)
            }
            try {
                val dateHeader = conn.getHeaderField("Date") ?: return@withContext null
                TrustedClock.parseHttpDate(dateHeader)
            } finally {
                conn.disconnect()
            }
        }.getOrNull()
    }
}
