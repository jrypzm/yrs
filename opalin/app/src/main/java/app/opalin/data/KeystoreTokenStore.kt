package app.opalin.data

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import app.opalin.core.auth.TokenStore
import app.opalin.core.auth.Tokens
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Keeps the OAuth tokens encrypted with a key that never leaves the Android Keystore. */
class KeystoreTokenStore(context: Context) : TokenStore {
    private val prefs = context.getSharedPreferences("auth", Context.MODE_PRIVATE)
    @Volatile private var cache: Tokens? = null
    @Volatile private var loaded = false

    override fun load(): Tokens? {
        if (loaded) return cache
        cache = prefs.getString("t", null)?.let { runCatching { TokensCodec.decode(decrypt(it)) }.getOrNull() }
        loaded = true
        return cache
    }

    override fun save(t: Tokens?) {
        cache = t
        loaded = true
        if (t == null) prefs.edit().remove("t").apply()
        else prefs.edit().putString("t", encrypt(TokensCodec.encode(t))).apply()
    }

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build()
        )
        return gen.generateKey()
    }

    private fun encrypt(plain: String): String {
        val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        val out = c.iv + c.doFinal(plain.toByteArray())
        return Base64.encodeToString(out, Base64.NO_WRAP)
    }

    private fun decrypt(s: String): String {
        val raw = Base64.decode(s, Base64.NO_WRAP)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, raw, 0, 12))
        return String(c.doFinal(raw, 12, raw.size - 12))
    }

    private companion object { const val ALIAS = "opalin-tokens" }
}

class PrefsVisitorStore(context: Context) : app.opalin.core.innertube.VisitorStore {
    private val prefs = context.getSharedPreferences("innertube", Context.MODE_PRIVATE)
    override var visitorData: String?
        get() = prefs.getString("visitor", null)
        set(v) { prefs.edit().putString("visitor", v).apply() }
}
