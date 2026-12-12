package com.example.day_loop

import android.app.Activity
import android.content.Intent
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.ClearTokenRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.auth.api.identity.RevokeAccessRequest
import com.google.android.gms.common.api.Scope
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Optional resource authorization, separate from app authentication. Tokens are never persisted. */
class SheetsAuthorization(private val activity: FlutterActivity) {
    private val scope = "https://www.googleapis.com/auth/drive.file"
    private val client get() = Identity.getAuthorizationClient(activity)
    private var pending: MethodChannel.Result? = null
    companion object { const val REQUEST_CODE = 7410 }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "sheets.authorize" -> {
                if (pending != null) { result.error("AUTH_BUSY", "Google authorization is already open", null); return }
                pending = result
                client.authorize(AuthorizationRequest.builder().setRequestedScopes(listOf(Scope(scope))).build())
                    .addOnSuccessListener { authorization ->
                        if (authorization.hasResolution()) {
                            if (call.argument<Boolean>("interactive") != true) {
                                pending = null
                                result.error("AUTH_REQUIRED", "Reconnect Google Sheets to authorize access", null)
                            } else {
                                try {
                                    activity.startIntentSenderForResult(authorization.pendingIntent!!.intentSender,
                                        REQUEST_CODE, null, 0, 0, 0)
                                } catch (error: Exception) { fail(error) }
                            }
                        } else finish(authorization)
                    }.addOnFailureListener { fail(it) }
            }
            "sheets.clearToken" -> client.clearToken(ClearTokenRequest.builder()
                .setToken(call.argument<String>("token") ?: "").build())
                .addOnSuccessListener { result.success(null) }
                .addOnFailureListener { result.error("GOOGLE_ACCESS", it.message, null) }
            "sheets.disconnect" -> client.revokeAccess(RevokeAccessRequest.builder()
                .setScopes(listOf(Scope(scope))).build())
                .addOnSuccessListener { result.success(null) }
                .addOnFailureListener { result.error("GOOGLE_ACCESS", it.message, null) }
        }
    }
    private fun finish(authorization: AuthorizationResult) {
        val result = pending ?: return
        pending = null
        if (!authorization.grantedScopes.contains(scope) || authorization.accessToken.isNullOrEmpty()) {
            result.error("AUTH_REQUIRED", "Google Sheets access was not granted", null)
        } else result.success(authorization.accessToken)
    }
    private fun fail(error: Exception) {
        pending?.error("GOOGLE_ACCESS", "Google Sheets authorization failed. Check Play services and the Google Cloud Android OAuth configuration. ${error.message}", null)
        pending = null
    }
    fun activityResult(request: Int, code: Int, data: Intent?): Boolean {
        if (request != REQUEST_CODE) return false
        if (code != Activity.RESULT_OK || data == null) {
            pending?.error("AUTH_REQUIRED", "Google authorization was cancelled", null); pending = null
        } else try { finish(client.getAuthorizationResultFromIntent(data)) } catch (error: Exception) { fail(error) }
        return true
    }
}
