package com.mflip.game

import android.app.Activity
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal class PlatformGames(private val activity: Activity) {
    private companion object {
        const val ACHIEVEMENTS_REQUEST_CODE = 8808
    }

    private val enabled get() = activity.getString(R.string.mflip_pgs_project).matches(Regex("[0-9]+"))

    fun register(messenger: BinaryMessenger) {
        if (enabled) PlayGamesSdk.initialize(activity)
        MethodChannel(messenger, "mflip/games").setMethodCallHandler { call, result ->
            if (!enabled) {
                result.success(null)
                return@setMethodCallHandler
            }
            val client = PlayGames.getGamesSignInClient(activity)
            when (call.method) {
                "status", "signIn" -> {
                    val task = if (call.method == "signIn") client.signIn() else client.isAuthenticated
                    task.addOnCompleteListener {
                        result.success(it.isSuccessful && it.result.isAuthenticated)
                    }
                }
                "code" -> {
                    val webClient = activity.getString(R.string.mflip_pgs_web_client)
                    if (webClient.isBlank()) result.success(null)
                    else client.requestServerSideAccess(webClient, false).addOnCompleteListener {
                        result.success(if (it.isSuccessful) it.result else null)
                    }
                }
                "player" -> PlayGames.getPlayersClient(activity).currentPlayer.addOnCompleteListener {
                    result.success(if (it.isSuccessful) it.result.playerId else null)
                }
                "unlock" -> {
                    val player = call.argument<String>("player")
                    val id = call.argument<String>("id")
                    PlayGames.getPlayersClient(activity).currentPlayer.addOnCompleteListener {
                        if (id.isNullOrBlank() || !it.isSuccessful || it.result.playerId != player) {
                            result.success(false)
                        } else {
                            PlayGames.getAchievementsClient(activity).unlockImmediate(id)
                                .addOnCompleteListener { unlock -> result.success(unlock.isSuccessful) }
                        }
                    }
                }
                "achievements" -> PlayGames.getAchievementsClient(activity).achievementsIntent
                    .addOnCompleteListener {
                        if (it.isSuccessful) {
                            @Suppress("DEPRECATION")
                            activity.startActivityForResult(it.result, ACHIEVEMENTS_REQUEST_CODE)
                        }
                        result.success(it.isSuccessful)
                    }
                else -> result.notImplemented()
            }
        }
    }
}
