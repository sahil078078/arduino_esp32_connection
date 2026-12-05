package app.arduino.esp32.controller.com

import org.apache.commons.compress.archivers.tar.TarArchiveEntry
import org.apache.commons.compress.archivers.tar.TarArchiveOutputStream
import org.apache.commons.compress.archivers.tar.TarConstants
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.attribute.PosixFileAttributeView
import java.util.zip.GZIPOutputStream

class CompilerRuntimeArchiveTest {
    @get:Rule
    val temporary = TemporaryFolder()

    @Test
    fun ubuntuHardLinkedNamesBecomeIndependentExecutableFiles() {
        val perl = "perl executable".toByteArray()
        val gunzip = "gzip executable".toByteArray()
        val archive = tar {
            addFile("usr/bin/perl", perl)
            addLink("usr/bin/perl5.38.2", "usr/bin/perl", TarConstants.LF_LINK)
            addLink("usr/bin/uncompress", "usr/bin/gunzip", TarConstants.LF_LINK)
            addFile("usr/bin/gunzip", gunzip)
        }
        val root = temporary.newFolder("runtime").toPath()
        CompilerRuntimeArchive.unpack(archive, root) {}

        val versionedPerl = root.resolve("usr/bin/perl5.38.2")
        val uncompress = root.resolve("usr/bin/uncompress")
        assertArrayEquals(perl, Files.readAllBytes(versionedPerl))
        assertArrayEquals(gunzip, Files.readAllBytes(uncompress))
        assertFalse(Files.isSameFile(versionedPerl, root.resolve("usr/bin/perl")))
        assertFalse(Files.isSameFile(uncompress, root.resolve("usr/bin/gunzip")))
        if (Files.getFileAttributeView(uncompress, PosixFileAttributeView::class.java) != null) {
            assertTrue(Files.isExecutable(uncompress))
        }
        Files.delete(root.resolve("usr/bin/gunzip"))
        assertArrayEquals(gunzip, Files.readAllBytes(uncompress))
    }

    @Test
    fun hardLinksCannotReferenceFilesOutsideCompilerStorage() {
        val outside = temporary.newFile("outside")
        outside.writeText("outside compiler data")
        val archive = tar { addLink("usr/bin/alias", "../outside", TarConstants.LF_LINK) }
        val root = temporary.newFolder("runtime").toPath()
        assertThrows(IOException::class.java) { CompilerRuntimeArchive.unpack(archive, root) {} }
        assertFalse(Files.exists(root.resolve("usr/bin/alias")))
    }

    @Test
    fun anArchiveSymlinkIsNeverFollowedDuringExtraction() {
        val outside = temporary.newFolder("outside")
        val archive = tar {
            addLink("usr", "../outside", TarConstants.LF_SYMLINK)
            addFile("usr/escaped", byteArrayOf(1))
        }
        val root = temporary.newFolder("runtime").toPath()
        assertThrows(IOException::class.java) { CompilerRuntimeArchive.unpack(archive, root) {} }
        assertFalse(File(outside, "escaped").exists())
    }

    private fun tar(entries: TarArchiveOutputStream.() -> Unit): File {
        val file = temporary.newFile("base.tar.gz")
        TarArchiveOutputStream(GZIPOutputStream(file.outputStream())).use(entries)
        return file
    }

    private fun TarArchiveOutputStream.addFile(name: String, bytes: ByteArray) {
        val entry = TarArchiveEntry(name).apply {
            mode = 0x1ed // 0755
            size = bytes.size.toLong()
        }
        putArchiveEntry(entry)
        write(bytes)
        closeArchiveEntry()
    }

    private fun TarArchiveOutputStream.addLink(name: String, target: String, type: Byte) {
        putArchiveEntry(TarArchiveEntry(name, type).apply { linkName = target })
        closeArchiveEntry()
    }
}
