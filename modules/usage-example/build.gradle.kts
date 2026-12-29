plugins {
    id("sollecitom.kotlin-test-support-conventions")
}

dependencies {
    testImplementation(projects.frameworkCore)
    testImplementation(projects.frameworkInMemory)
    testImplementation(projects.frameworkTestUtils)
    testImplementation(projects.companyDomain)
    testImplementation(projects.companySdk)
    testImplementation(projects.companyTestUtils)
    testImplementation(platform(libs.kotlinx.coroutines.bom))
    testImplementation(libs.kotlinx.coroutines.core)
    testImplementation(libs.sollecitom.swissknife.kotlin.failure.policy)
}
