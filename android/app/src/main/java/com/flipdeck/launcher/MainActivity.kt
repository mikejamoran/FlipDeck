package com.flipdeck.launcher

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.flipdeck.launcher.hinge.HingeState
import com.flipdeck.launcher.hinge.ManualHingeSource
import com.flipdeck.launcher.ui.FlipDeckApp
import com.flipdeck.launcher.ui.theme.FlipDeckTheme

class MainActivity : ComponentActivity() {

    // Manual source so the UI runs on an emulator/device without Shizuku: tap the
    // "FlipDeck" title (open face) or anywhere on the music face to flip. Swap for
    // ShizukuHingeSource once the spike confirms the hardware contract.
    private val hinge = ManualHingeSource(initial = HingeState.OPEN)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        hinge.start()
        setContent {
            val state by hinge.state.collectAsStateWithLifecycle()
            FlipDeckTheme {
                FlipDeckApp(hinge = state, onToggleHinge = { hinge.toggle() })
            }
        }
    }

    // We're the HOME app, so pressing Home should do nothing (already home).
    override fun onNewIntent(intent: android.content.Intent?) {
        super.onNewIntent(intent)
    }

    override fun onDestroy() {
        super.onDestroy()
        hinge.stop()
    }
}
