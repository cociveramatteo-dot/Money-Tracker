package com.bucktrail.android.auth

import org.junit.Test
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull

class AppleWebSignInTest {
    @Test fun refreshTokenIsReadFromTheFragment() {
        val url = "bucktrail://auth-callback#access_token=aaa&expires_in=3600&refresh_token=rrr&token_type=bearer"
        assertEquals("rrr", SocialSignInCoordinator.refreshTokenFrom(url))
    }

    @Test fun otherLinksAreIgnored() {
        assertNull(SocialSignInCoordinator.refreshTokenFrom("bucktrail://home"))
        assertNull(SocialSignInCoordinator.refreshTokenFrom("https://example.com/#refresh_token=x"))
        assertNull(SocialSignInCoordinator.refreshTokenFrom(null))
    }

    @Test fun errorsAndEmptyTokensGiveNothing() {
        assertNull(SocialSignInCoordinator.refreshTokenFrom("bucktrail://auth-callback#error=access_denied"))
        assertNull(SocialSignInCoordinator.refreshTokenFrom("bucktrail://auth-callback#refresh_token="))
    }

    @Test fun authorizeUrlPointsToSupabaseAndBackToTheApp() {
        assertEquals(
            "https://x.supabase.co/auth/v1/authorize?provider=apple&redirect_to=bucktrail%3A%2F%2Fauth-callback",
            SocialSignInCoordinator.appleAuthorizeUrl("https://x.supabase.co/"),
        )
    }
}
