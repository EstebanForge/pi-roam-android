package com.estebanforge.piroam

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class NavGuardTest {

    private val loop = "http://127.0.0.1:7832"
    private val server = "https://zenless.tail-net.ts.net:48444"

    @Test
    fun `same app origin stays in app`() {
        assertEquals("$loop/", NavGuard.resolveInApp(loop, server, "$loop/"))
        assertEquals("$loop/w/a", NavGuard.resolveInApp(loop, server, "$loop/w/a"))
    }

    @Test
    fun `server origin is rewritten onto loopback keeping path query fragment`() {
        val link = "$server/_pi-roam/sign-in/owner/#tok%201"
        assertEquals(
            "$loop/_pi-roam/sign-in/owner/#tok%201",
            NavGuard.resolveInApp(loop, server, link),
        )
        assertEquals(
            "$loop/w/a?x=1&y=2#frag",
            NavGuard.resolveInApp(loop, server, "$server/w/a?x=1&y=2#frag"),
        )
    }

    @Test
    fun `default and explicit ports are the same origin`() {
        assertEquals(
            "$loop/x",
            NavGuard.resolveInApp(loop, "https://box.ts.net", "https://box.ts.net:443/x"),
        )
        assertEquals("https://box.ts.net", NavGuard.originOf("https://BOX.ts.net:443/"))
        assertEquals("http://box", NavGuard.originOf("http://box:80/"))
    }

    @Test
    fun `foreign hosts and schemes open externally`() {
        assertNull(NavGuard.resolveInApp(loop, server, "https://evil.example.com/phish"))
        assertNull(NavGuard.resolveInApp(loop, server, "$server.evil.example.com/"))
        assertNull(NavGuard.resolveInApp(loop, server, "http://zenless.tail-net.ts.net:48444/"))
        assertNull(NavGuard.resolveInApp(loop, server, "javascript:alert(1)"))
        assertNull(NavGuard.resolveInApp(loop, server, "file:///etc/hosts"))
        assertNull(NavGuard.resolveInApp(loop, server, "about:blank"))
    }

    @Test
    fun `junk input fails closed`() {
        assertNull(NavGuard.resolveInApp(null, server, "$server/"))
        assertNull(NavGuard.resolveInApp(loop, null, "https://other.example/"))
        assertNull(NavGuard.resolveInApp(loop, server, null))
        assertNull(NavGuard.resolveInApp(loop, server, "not a url"))
        assertNull(NavGuard.resolveInApp(loop, server, "://no-scheme"))
    }

    @Test
    fun `host case differences still match`() {
        assertEquals(
            "$loop/x",
            NavGuard.resolveInApp(loop, "https://ZENLESS.Tail-Net.ts.net:48444", "https://zenless.tail-net.ts.net:48444/x"),
        )
    }
}
