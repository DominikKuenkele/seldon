package de.dominikkuenkele.seldon

import android.app.Activity
import android.os.CancellationSignal
import androidx.core.content.ContextCompat
import androidx.credentials.CreateCredentialResponse
import androidx.credentials.CreatePublicKeyCredentialRequest
import androidx.credentials.CreatePublicKeyCredentialResponse
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.GetPublicKeyCredentialOption
import androidx.credentials.PublicKeyCredential
import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.CreateCredentialProviderConfigurationException
import androidx.credentials.exceptions.CreateCredentialUnsupportedException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.GetCredentialProviderConfigurationException
import androidx.credentials.exceptions.GetCredentialUnsupportedException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Passkeys through the platform's Credential Manager only, without Google Play
 * Services, so the app stays free software. Without Play Services this needs a
 * credential provider on Android 14 or newer.
 */
class PasskeyChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val credentials = CredentialManager.create(activity)
    private val mainThread = ContextCompat.getMainExecutor(activity)

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, "seldon/passkeys").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val optionsJson = call.arguments as String
        when (call.method) {
            "create" -> create(optionsJson, result)
            "get" -> get(optionsJson, result)
            else -> result.notImplemented()
        }
    }

    private fun create(optionsJson: String, result: MethodChannel.Result) {
        credentials.createCredentialAsync(
            activity,
            CreatePublicKeyCredentialRequest(optionsJson),
            CancellationSignal(),
            mainThread,
            object : CredentialManagerCallback<CreateCredentialResponse, CreateCredentialException> {
                override fun onResult(response: CreateCredentialResponse) {
                    result.success((response as CreatePublicKeyCredentialResponse).registrationResponseJson)
                }

                override fun onError(e: CreateCredentialException) {
                    val code = when (e) {
                        is CreateCredentialCancellationException -> "cancelled"
                        is CreateCredentialProviderConfigurationException,
                        is CreateCredentialUnsupportedException -> "unsupported"
                        else -> "rejected"
                    }
                    result.error(code, e.message, null)
                }
            },
        )
    }

    private fun get(optionsJson: String, result: MethodChannel.Result) {
        credentials.getCredentialAsync(
            activity,
            GetCredentialRequest(listOf(GetPublicKeyCredentialOption(optionsJson))),
            CancellationSignal(),
            mainThread,
            object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                override fun onResult(response: GetCredentialResponse) {
                    val credential = response.credential
                    if (credential is PublicKeyCredential) {
                        result.success(credential.authenticationResponseJson)
                    } else {
                        result.error("rejected", "not a passkey", null)
                    }
                }

                override fun onError(e: GetCredentialException) {
                    val code = when (e) {
                        is GetCredentialCancellationException -> "cancelled"
                        is GetCredentialProviderConfigurationException,
                        is GetCredentialUnsupportedException -> "unsupported"
                        else -> "rejected"
                    }
                    result.error(code, e.message, null)
                }
            },
        )
    }
}
