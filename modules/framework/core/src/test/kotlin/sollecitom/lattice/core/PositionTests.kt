package sollecitom.lattice.core

import assertk.assertThat
import assertk.assertions.hasMessage
import assertk.assertions.isEqualTo
import assertk.assertions.isNull
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.TestInstance
import org.junit.jupiter.api.TestInstance.Lifecycle.PER_CLASS
import sollecitom.libs.swissknife.kotlin.failure.policy.catchingFailures
import sollecitom.libs.swissknife.test.utils.assertions.failedThrowing

@TestInstance(PER_CLASS)
class PositionTests {

    @Test
    fun `the distance between related positions`() {

        val distance = OffsetPosition(partition = 1, offset = 4).distanceToOrNull(OffsetPosition(partition = 1, offset = 9))

        assertThat(distance).isEqualTo(5L)
    }

    @Test
    fun `the distance between positions in different partitions`() {

        val distance = OffsetPosition(partition = 1, offset = 4).distanceToOrNull(OffsetPosition(partition = 2, offset = 9))

        assertThat(distance).isNull()
    }

    @Test
    fun `an implementation failing to measure the distance between related positions`() {

        val attempt = catchingFailures { UnmeasurablePosition(partition = 1).distanceToOrNull(UnmeasurablePosition(partition = 1)) }

        assertThat(attempt).failedThrowing<IllegalStateException>().hasMessage(UNMEASURABLE)
    }

    private data class OffsetPosition(override val partition: Int, override val offset: Long) : Position {

        override fun encode() = "$partition:$offset"
    }

    private data class UnmeasurablePosition(override val partition: Int) : Position {

        override val offset = 0L

        override fun encode() = "$partition"

        override fun distanceTo(other: Position): Long = error(UNMEASURABLE)
    }

    private companion object {
        const val UNMEASURABLE = "the distance can't be measured"
    }
}
