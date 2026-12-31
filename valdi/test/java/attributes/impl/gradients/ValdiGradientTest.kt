package com.snap.valdi.attributes.impl.gradients

import android.graphics.Color
import com.snap.valdi.exceptions.AttributeError
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], manifest = Config.NONE)
class ValdiGradientTest {

    // Red to blue from the left to the right, as the runtime hands it over.
    private val leftToRight = arrayOf<Any>(arrayOf<Any>(0xFF0000FFL, 0x0000FFFFL), arrayOf<Any>(0.0, 1.0), 6, false)

    @Suppress("UNCHECKED_CAST")
    private fun gradientData(vararg more: Any?): Array<Any> = arrayOf<Any?>(*leftToRight, *more) as Array<Any>

    @Test
    fun aGradientWithAColorSpaceIsMixedAsOneWithout() {
        // The start of a conic gradient, which a linear one has not, and the color space of "in oklab".
        for (data in listOf(gradientData(), gradientData(null, 1), gradientData(null, 1, true))) {
            val gradient = ValdiGradient.fromGradientData(data)
            assertEquals(ValdiGradient.GradientType.LINEAR, gradient.gradientType)
            assertEquals(6, gradient.orientation)
            assertArrayEquals(intArrayOf(Color.RED, Color.BLUE), gradient.colors)
            assertArrayEquals(floatArrayOf(0f, 1f), gradient.locations, 0f)
        }
    }

    @Test
    fun aGradientWithoutAllOfItsPartsIsRefused() {
        assertThrows(AttributeError::class.java) { ValdiGradient.fromGradientData(leftToRight.copyOf(3).requireNoNulls()) }
    }
}
