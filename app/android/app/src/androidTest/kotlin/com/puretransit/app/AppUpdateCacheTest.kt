@file:Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")

package com.puretransit.app

import android.app.Activity
import android.system.Os
import android.test.InstrumentationTestCase
import java.io.File
import java.io.IOException

/** 在应用沙箱内模拟系统缓存根的别名，不依赖 ROM 是否恰好有这个别名。 */
class AppUpdateCacheTest : InstrumentationTestCase() {
    private lateinit var root: File

    override fun setUp() {
        super.setUp()
        root = File(instrumentation.targetContext.cacheDir, "update-test-${System.nanoTime()}")
        check(root.mkdir())
    }

    override fun tearDown() {
        try {
            root.deleteRecursively()
        } finally {
            super.tearDown()
        }
    }

    private fun installer(cache: () -> File): AppUpdateInstaller {
        lateinit var installer: AppUpdateInstaller
        instrumentation.runOnMainSync {
            installer = AppUpdateInstaller(object : Activity() {
                override fun getCacheDir() = cache()
            })
        }
        return installer
    }

    fun testSystemCacheAliasAcceptsRegularDownload() {
        val cache = File(root, "cache").apply { mkdir() }
        val alias = File(root, "alias")
        Os.symlink(cache.path, alias.path)
        try {
            val path = checkNotNull(installer { alias }.cachePath())
            val apk = File(path, "${"a".repeat(64)}.apk").apply { writeText("fixture") }
            assertEquals(File(cache, "app-updates").canonicalFile, apk.parentFile)
            assertEquals(apk.canonicalFile, apk.absoluteFile)
        } finally {
            alias.delete()
        }
    }

    fun testLinkedUpdateDirectoryIsNotHandedToDownloader() {
        val other = File(root, "other").apply { mkdir() }
        val link = File(root, "app-updates")
        Os.symlink(other.path, link.path)
        try {
            assertNull(installer { root }.cachePath())
        } finally {
            link.delete()
        }
    }

    fun testUnavailableCacheDoesNotThrowAcrossPlatformChannel() {
        assertNull(installer { throw IOException("cache unavailable") }.cachePath())
    }
}
