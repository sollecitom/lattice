package sollecitom.lattice.test.utils

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.coroutineScope
import sollecitom.lattice.core.Lattice
import sollecitom.lattice.core.LatticeEnvironment
import sollecitom.lattice.inmemory.InMemoryLatticeEnvironment
import sollecitom.lattice.inmemory.Projections

class LatticeUnderTest(lattice: Lattice, val projections: Projections) : Lattice by lattice

suspend fun latticeTest(
    partitionCount: Int = 4,
    register: LatticeEnvironment.() -> Unit,
    body: suspend CoroutineScope.(LatticeUnderTest) -> Unit,
): Unit = coroutineScope {

    val environment = InMemoryLatticeEnvironment(partitionCount)
    environment.register()
    val lattice = LatticeUnderTest(environment.start(), environment.projectionsUnderTest)
    try {
        body(lattice)
    } finally {
        lattice.stop()
    }
}
