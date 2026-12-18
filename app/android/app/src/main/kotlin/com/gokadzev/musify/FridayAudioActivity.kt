package com.gokadzev.musify

import android.media.audiofx.AudioEffect
import android.media.audiofx.LoudnessEnhancer
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel

class FridayAudioActivity : AudioServiceActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    if (!flutterEngine.plugins.has(VolumeBoostPlugin::class.java)) {
      flutterEngine.plugins.add(VolumeBoostPlugin())
    }
  }
}

/** Bound to the shared audio-service engine, not the lifetime of an Activity. */
private class VolumeBoostPlugin : FlutterPlugin {
  private lateinit var channel: MethodChannel
  private var effect: LoudnessEnhancer? = null
  private var session = 0

  override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    channel = MethodChannel(binding.binaryMessenger, "friday_music/volume_boost")
    channel.setMethodCallHandler { call, result ->
      if (call.method != "apply") {
        result.notImplemented()
      } else {
        val id = call.argument<Int>("sessionId") ?: 0
        val gain = (call.argument<Int>("gainMillibels") ?: 0).coerceIn(0, 352)
        result.success(apply(id, gain))
      }
    }
  }

  private fun apply(id: Int, gain: Int): Boolean {
    if (id <= 0 || gain == 0) {
      release()
      return true
    }
    if (session != id) release()
    return try {
      val current = effect ?: LoudnessEnhancer(id).also {
        effect = it
        session = id
      }
      current.setTargetGain(gain)
      if (current.setEnabled(true) == AudioEffect.SUCCESS) {
        true
      } else {
        release()
        false
      }
    } catch (_: RuntimeException) {
      // An unsupported effect must never interfere with starting playback.
      release()
      false
    }
  }

  private fun release() {
    val previous = effect
    effect = null
    session = 0
    try {
      previous?.release()
    } catch (_: RuntimeException) {
      // The audio session can disappear while releasing its effect.
    }
  }

  override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    channel.setMethodCallHandler(null)
    release()
  }
}
