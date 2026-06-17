package com.flipdeck.launcher.data

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Immutable

@Immutable
data class GameSystem(
    val id: String,
    val name: String,
    val shortName: String,
    val accent: Long,            // ARGB, e.g. 0xFFE60012
    val games: List<Game>,
)

@Immutable
data class Game(
    val title: String,
    val year: String? = null,
)

@Immutable
data class InstalledApp(
    val label: String,
    val packageName: String,
)

/**
 * Placeholder library so the emulation frontend has something to render before
 * real ROM scanning / a metadata source (Daijishō-style) is wired in.
 */
object SampleLibrary {
    val systems = listOf(
        GameSystem("nes", "Nintendo Entertainment System", "NES", 0xFFE60012, listOf(
            Game("Super Mario Bros.", "1985"),
            Game("The Legend of Zelda", "1986"),
            Game("Metroid", "1986"),
            Game("Mega Man 2", "1988"),
        )),
        GameSystem("snes", "Super Nintendo", "SNES", 0xFF5B4B8A, listOf(
            Game("Super Metroid", "1994"),
            Game("Chrono Trigger", "1995"),
            Game("Super Mario World", "1990"),
        )),
        GameSystem("gba", "Game Boy Advance", "GBA", 0xFF4B3FAE, listOf(
            Game("Metroid Fusion", "2002"),
            Game("Golden Sun", "2001"),
            Game("Mario Kart: Super Circuit", "2001"),
        )),
        GameSystem("genesis", "Sega Genesis", "MD", 0xFF1E5AA8, listOf(
            Game("Sonic the Hedgehog 2", "1992"),
            Game("Streets of Rage 2", "1992"),
            Game("Gunstar Heroes", "1993"),
        )),
        GameSystem("ps1", "Sony PlayStation", "PS1", 0xFF3A3A3A, listOf(
            Game("Final Fantasy VII", "1997"),
            Game("Metal Gear Solid", "1998"),
            Game("Castlevania: SotN", "1997"),
        )),
    )
}

/** Best-effort scan of launchable apps — used to surface installed emulators. */
object AppScanner {
    fun launchableApps(context: Context): List<InstalledApp> {
        val pm = context.packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(intent, 0)
            .map { InstalledApp(it.loadLabel(pm).toString(), it.activityInfo.packageName) }
            .distinctBy { it.packageName }
            .sortedBy { it.label.lowercase() }
    }
}
