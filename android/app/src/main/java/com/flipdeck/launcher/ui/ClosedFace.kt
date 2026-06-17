package com.flipdeck.launcher.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * Closed face = the music / ambient face shown when the screen is swiveled shut
 * (the device looks like an MP3 player). Transport is a placeholder until Media3
 * is wired in. Tapping anywhere toggles the hinge while on the manual source.
 */
@Composable
fun ClosedFace(onTap: () -> Unit) {
    Column(
        modifier = Modifier.fillMaxSize().clickable { onTap() }.padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Box(
            modifier = Modifier.size(160.dp).clip(RoundedCornerShape(20.dp)).background(Color(0xFF1B202B)),
            contentAlignment = Alignment.Center,
        ) {
            Text("♪", color = Color(0xFF7C5CFF), fontSize = 56.sp)
        }

        Spacer(Modifier.height(20.dp))
        Text("Nothing playing", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
        Text("Closed face · music + ambient", color = Color(0xFF8A93A6), fontSize = 12.sp)

        Spacer(Modifier.height(20.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(24.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Filled.SkipPrevious, contentDescription = "Previous", tint = Color.White)
            Box(
                modifier = Modifier.size(56.dp).clip(CircleShape).background(Color(0xFF7C5CFF)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Filled.PlayArrow, contentDescription = "Play", tint = Color.White)
            }
            Icon(Icons.Filled.SkipNext, contentDescription = "Next", tint = Color.White)
        }
    }
}
