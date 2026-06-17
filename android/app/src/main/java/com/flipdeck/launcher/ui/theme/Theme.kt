package com.flipdeck.launcher.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

private val FlipDeckColors = darkColorScheme(
    primary = Color(0xFF7C5CFF),
    background = Color(0xFF0B0D12),
    surface = Color(0xFF151922),
    onPrimary = Color.White,
    onBackground = Color.White,
    onSurface = Color.White,
)

@Composable
fun FlipDeckTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = FlipDeckColors, content = content)
}
