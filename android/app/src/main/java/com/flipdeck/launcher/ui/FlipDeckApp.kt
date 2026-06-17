package com.flipdeck.launcher.ui

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.flipdeck.launcher.hinge.HingeState

/**
 * Root surface. The hinge state picks the face; the flip is a real-time crossfade.
 * UNKNOWN falls through to the open (launcher) face.
 */
@Composable
fun FlipDeckApp(
    hinge: HingeState,
    onToggleHinge: () -> Unit,
) {
    Surface(modifier = Modifier.fillMaxSize()) {
        Crossfade(
            targetState = hinge == HingeState.CLOSED,
            animationSpec = tween(durationMillis = 280),
            label = "hinge-face",
        ) { closed ->
            Box(Modifier.fillMaxSize()) {
                if (closed) {
                    ClosedFace(onTap = onToggleHinge)
                } else {
                    OpenFace(onToggleHinge = onToggleHinge)
                }
            }
        }
    }
}
