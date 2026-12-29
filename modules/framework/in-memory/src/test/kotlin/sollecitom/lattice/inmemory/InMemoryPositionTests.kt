package sollecitom.lattice.inmemory

import sollecitom.libs.swissknife.kotlin.failure.policy.catchingFailures
import assertk.assertThat
import assertk.assertions.isEqualTo
import assertk.assertions.isGreaterThan
import assertk.assertions.isNull
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.TestInstance
import org.junit.jupiter.api.TestInstance.Lifecycle.PER_CLASS
import assertk.assertions.messageContains
import assertk.assertions.containsOnly
import sollecitom.lattice.core.Freshness
import sollecitom.lattice.core.MAX_ROUTING_KEY_LENGTH
import sollecitom.lattice.core.distanceToOrNull
import sollecitom.lattice.core.validRoutingKey
import sollecitom.libs.swissknife.test.utils.assertions.failedThrowing

@TestInstance(PER_CLASS)
class FreshnessTests {

    @Test
    fun `collapses several positions in one partition to the strongest`() {

        val constraint = Freshness.AtLeast(InMemoryPosition(1, 4), InMemoryPosition(1, 9), InMemoryPosition(2, 3))

        assertThat(constraint.positions).containsOnly(InMemoryPosition(1, 9), InMemoryPosition(2, 3))
    }

    @Test
    fun `refuses an empty constraint`() {

        assertThat(catchingFailures { Freshness.AtLeast(emptySet()) }).failedThrowing<IllegalArgumentException>()
    }
}

@TestInstance(PER_CLASS)
class RoutingKeyTests {

    @Test
    fun `refuses a blank key, which would collapse every instance onto one partition`() {

        assertThat(catchingFailures { validRoutingKey("  ", "commandKey of 'account'") })
            .failedThrowing<IllegalArgumentException>()
            .messageContains("account")
    }

    @Test
    fun `refuses an oversized key`() {

        assertThat(catchingFailures { validRoutingKey("x".repeat(MAX_ROUTING_KEY_LENGTH + 1), "eventKey") })
            .failedThrowing<IllegalArgumentException>()
    }

    @Test
    fun `passes an ordinary key through`() {

        assertThat(validRoutingKey("acc-1", "commandKey")).isEqualTo("acc-1")
    }
}

@TestInstance(PER_CLASS)
class InMemoryPositionTests {

    @Test
    fun `encodes and decodes back to itself`() {

        val position = InMemoryPosition(partition = 7, offset = 42)

        assertThat(InMemoryPositions.decode(position.encode())).isEqualTo(position)
    }

    @Test
    fun `refuses to decode another scheme`() {

        assertThat(catchingFailures { InMemoryPositions.decode("pulsar1:7:AAAA") })
            .failedThrowing<IllegalArgumentException>()
    }

    @Test
    fun `orders within a partition`() {

        assertThat(InMemoryPosition(1, 5)).isGreaterThan(InMemoryPosition(1, 4))
    }

    @Test
    fun `measures distance within a partition, signed`() {

        assertThat(InMemoryPosition(1, 4).distanceTo(InMemoryPosition(1, 9))).isEqualTo(5L)
        assertThat(InMemoryPosition(1, 9).distanceTo(InMemoryPosition(1, 4))).isEqualTo(-5L)
    }

    @Test
    fun `refuses to relate positions in different partitions`() {

        assertThat(catchingFailures { InMemoryPosition(1, 5) > InMemoryPosition(2, 4) })
            .failedThrowing<IllegalArgumentException>()

        assertThat(catchingFailures { InMemoryPosition(1, 5).distanceTo(InMemoryPosition(2, 4)) })
            .failedThrowing<IllegalArgumentException>()
    }

    @Test
    fun `distanceToOrNull yields null rather than throwing across partitions`() {

        assertThat(InMemoryPosition(1, 4).distanceToOrNull(InMemoryPosition(1, 9))).isEqualTo(5L)
        assertThat(InMemoryPosition(1, 4).distanceToOrNull(InMemoryPosition(2, 9))).isNull()
    }
}
