package app.opalin

import android.app.Application
import android.content.Context
import android.content.pm.ActivityInfo
import androidx.activity.ComponentActivity
import androidx.test.core.app.ApplicationProvider
import app.opalin.download.DownloadStore
import org.junit.rules.ExternalResource
import org.robolectric.Shadows.shadowOf
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Offline media for player tests: a short silent WAV, optionally saved as a finished download. */
object TestMedia {
    fun wav(file: File, seconds: Int = 30): File {
        val rate = 8000
        val data = rate * 2 * seconds
        val b = ByteBuffer.allocate(44 + data).order(ByteOrder.LITTLE_ENDIAN)
        b.put("RIFF".toByteArray()).putInt(36 + data).put("WAVE".toByteArray())
        b.put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(1).putInt(rate).putInt(rate * 2).putShort(2).putShort(16)
        b.put("data".toByteArray()).putInt(data)
        file.parentFile?.mkdirs()
        file.writeBytes(b.array())
        return file
    }

    /** Makes [id] play from local storage, so no network is involved. */
    fun download(ctx: Context, id: String, title: String = "Local $id") {
        val dir = DownloadStore.dir(ctx, id).apply { mkdirs() }
        wav(File(dir, "video.wav"))
        DownloadStore.writeMeta(dir, id, title, "Channel", "audio", "video.wav", null, emptyList())
    }
}

/** Lets compose tests host a bare ComponentActivity in every build variant. */
class RegisterComponentActivity : ExternalResource() {
    override fun before() {
        val app = ApplicationProvider.getApplicationContext<Application>()
        shadowOf(app.packageManager).addOrUpdateActivity(ActivityInfo().apply { name = ComponentActivity::class.java.name; packageName = app.packageName })
    }
}
