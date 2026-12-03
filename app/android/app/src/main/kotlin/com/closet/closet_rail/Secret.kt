package com.closet.closet_rail

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** lib/chatgpt.dart's sign-in: kept on this phone only (AES-GCM, its key never leaves the Android Keystore), in the folder
 * Android's backups leave out; and the browser's page for it. Nothing here is logged. */
object Secret {
    private const val KEY = "ambara-chatgpt"

    private fun file(c: Context) = AtomicFile(File(c.noBackupFilesDir, "chatgpt.bin"))

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(KEY, null) as? SecretKey)?.let { return it }
        val spec = KeyGenParameterSpec.Builder(KEY, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply { init(spec) }.generateKey()
    }

    /** null: nothing kept, or it can't be read any more (its key is gone): signed out. */
    fun read(c: Context): String? = try {
        val b = file(c).readFully()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, b, 0, 12)) }
        String(cipher.doFinal(b, 12, b.size - 12), Charsets.UTF_8)
    } catch (e: Exception) {
        null
    }

    fun write(c: Context, text: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) } // its own 12 random bytes each time
        val b = cipher.iv + cipher.doFinal(text.toByteArray(Charsets.UTF_8))
        val f = file(c)
        val out = f.startWrite()
        try {
            out.write(b)
            f.finishWrite(out)
        } catch (e: Exception) {
            f.failWrite(out)
            throw e
        }
    }

    /** OpenAI's sign-in page, over Ambara in the browser's own tab (a Custom Tab; another browser opens it as a page). */
    fun signIn(a: Activity, url: String?): Boolean {
        val u = Uri.parse(url ?: return false)
        if (u.scheme != "https" || u.host != "auth.openai.com") return false
        return try {
            a.startActivity(Intent(Intent.ACTION_VIEW, u).putExtras(Bundle().apply { putBinder("android.support.customtabs.extra.SESSION", null) }))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    /** Ambara again, the browser's tab over it closed. */
    fun toFront(a: Activity) =
        a.startActivity(Intent(a, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
}
