package com.streak.app

import org.junit.Assert.assertEquals
import org.junit.Test

class RowPitchTest {

    @Test
    fun `a short widget is filled by whole rows`() {
        assertEquals(117f / 4, rowPitch(117f, 6), 0.01f)
    }

    @Test
    fun `every goal shows once they fit`() {
        assertEquals(40f, rowPitch(240f, 6), 0.01f)
    }

    @Test
    fun `rows never shrink below a tappable size or balloon`() {
        assertEquals(28f, rowPitch(10f, 6), 0.01f)
        assertEquals(52f, rowPitch(400f, 1), 0.01f)
        assertEquals(52f, rowPitch(400f, 0), 0.01f)
    }
}
