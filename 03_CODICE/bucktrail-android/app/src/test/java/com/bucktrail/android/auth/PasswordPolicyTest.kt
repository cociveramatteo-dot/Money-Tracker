package com.bucktrail.android.auth

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PasswordPolicyTest {
    @Test fun criteriaOneByOne() {
        assertEquals(listOf(false, false, false, false, false), PasswordPolicy.evaluate(""))
        assertEquals(listOf(true, true, false, false, false), PasswordPolicy.evaluate("abcdefgh"))
        assertEquals(listOf(true, false, true, false, false), PasswordPolicy.evaluate("ABCDEFGH"))
        assertEquals(listOf(true, false, false, true, false), PasswordPolicy.evaluate("12345678"))
        assertEquals(listOf(true, false, false, false, true), PasswordPolicy.evaluate("!!!!!!!!"))
        assertEquals(listOf(false, true, true, true, true), PasswordPolicy.evaluate("aA1!"))
    }

    @Test fun validOnlyWhenAllFiveAreMet() {
        assertTrue(PasswordPolicy.isValid("Ciao-1234"))
        assertFalse(PasswordPolicy.isValid("Ciao1234"))
        assertFalse(PasswordPolicy.isValid("ciao-1234"))
        assertFalse(PasswordPolicy.isValid("CIAO-1234"))
        assertFalse(PasswordPolicy.isValid("Ciao-abcd"))
        assertFalse(PasswordPolicy.isValid("Ci-1234"))
    }

    @Test fun spacesAreNotSpecialButAccentsAndSymbolsAre() {
        assertFalse(PasswordPolicy.evaluate("Ciao 1234")[4])
        assertTrue(PasswordPolicy.evaluate("Ciaoè1234")[4])
        assertTrue(PasswordPolicy.evaluate("Ciao_1234")[4])
        assertTrue(PasswordPolicy.evaluate("Ciao€1234")[4])
    }
}
