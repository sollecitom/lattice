plugins {
    id("sollecitom.kotlin-test-support-conventions")
    id("sollecitom.maven-publish-conventions")
}

dependencies {
    api(projects.frameworkCore)
    api(projects.companyDomain)
    api(projects.frameworkTestUtils)
}
