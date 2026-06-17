package com.flipdeck.launcher.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items as gridItems
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flipdeck.launcher.data.GameSystem
import com.flipdeck.launcher.data.SampleLibrary

/**
 * Open face = the retro-emulation frontend (EmulationStation / Daijishō style):
 * a row of systems across the square screen and a grid of games for the picked
 * system. Tapping the title toggles the hinge while we're on the manual source.
 */
@Composable
fun OpenFace(onToggleHinge: () -> Unit) {
    var selected by remember { mutableStateOf(SampleLibrary.systems.first()) }

    Column(Modifier.fillMaxSize().padding(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "FlipDeck",
                color = Color.White,
                fontSize = 22.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f).clickable { onToggleHinge() },
            )
            Text(selected.shortName, color = Color(selected.accent), fontWeight = FontWeight.SemiBold)
        }

        Spacer(Modifier.height(12.dp))
        SystemCarousel(selected) { selected = it }

        Spacer(Modifier.height(16.dp))
        Text(selected.name, color = Color.White, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(8.dp))
        GameGrid(selected)
    }
}

@Composable
private fun SystemCarousel(selected: GameSystem, onSelect: (GameSystem) -> Unit) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        items(SampleLibrary.systems) { sys ->
            val isSelected = sys.id == selected.id
            Box(
                modifier = Modifier
                    .size(width = 92.dp, height = 64.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (isSelected) Color(sys.accent) else Color(0xFF1B202B))
                    .clickable { onSelect(sys) },
                contentAlignment = Alignment.Center,
            ) {
                Text(sys.shortName, color = Color.White, fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
private fun GameGrid(system: GameSystem) {
    LazyVerticalGrid(
        columns = GridCells.Fixed(2),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        gridItems(system.games) { game ->
            Column(
                Modifier
                    .clip(RoundedCornerShape(12.dp))
                    .background(Color(0xFF151922))
                    .padding(12.dp)
                    .fillMaxWidth(),
            ) {
                // Box-art placeholder until scraping is wired in.
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(72.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .background(Color(system.accent).copy(alpha = 0.25f)),
                )
                Spacer(Modifier.height(8.dp))
                Text(game.title, color = Color.White, fontWeight = FontWeight.Medium, fontSize = 13.sp)
                game.year?.let { Text(it, color = Color(0xFF8A93A6), fontSize = 11.sp) }
            }
        }
    }
}
