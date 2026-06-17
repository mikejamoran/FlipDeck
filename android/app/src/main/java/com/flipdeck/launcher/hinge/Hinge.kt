package com.flipdeck.launcher.hinge

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** Physical swivel state of the RG Rotate hinge. */
enum class HingeState { OPEN, CLOSED, UNKNOWN }

/**
 * A source of hinge open/closed transitions.
 *
 * On the real device the swivel Hall sensor surfaces as gpio-keys input events
 * on /dev/input/event2 (per the flipx project and the spike under ../../spike):
 *   KEY_F12 DOWN = closed, KEY_F12 UP = open, KEY_F9 DOWN = wake-from-sleep open.
 * Those are readable by the `shell` uid, so the production source reads them via
 * Shizuku — no root. Until that path is validated on hardware, [ManualHingeSource]
 * lets the whole UI be built and demoed on an emulator.
 */
interface HingeSource {
    val state: StateFlow<HingeState>
    fun start()
    fun stop()
}

/** Dev/emulator source: flip by hand (tap targets in the UI call [toggle]). */
class ManualHingeSource(initial: HingeState = HingeState.OPEN) : HingeSource {
    private val _state = MutableStateFlow(initial)
    override val state: StateFlow<HingeState> = _state.asStateFlow()

    override fun start() {}
    override fun stop() {}

    fun toggle() {
        _state.value = if (_state.value == HingeState.OPEN) HingeState.CLOSED else HingeState.OPEN
    }

    fun set(s: HingeState) { _state.value = s }
}

/**
 * Production source: reads gpio-keys events as the `shell` uid via Shizuku.
 *
 * Remaining wiring (gated on the spike confirming the node + key codes):
 *   1. Require Shizuku  (rikka.shizuku.Shizuku.pingBinder() + permission grant).
 *   2. Bind a Shizuku UserService that runs, as shell:  getevent -l $node
 *   3. Feed each stdout row to [onLine]; push transitions to [state].
 *
 * The parsing is implemented and unit-testable now; only the process binding is
 * a TODO, so the codes are easy to correct once the hardware is confirmed.
 */
class ShizukuHingeSource(
    private val node: String = "/dev/input/event2",
) : HingeSource {
    private val _state = MutableStateFlow(HingeState.UNKNOWN)
    override val state: StateFlow<HingeState> = _state.asStateFlow()

    override fun start() {
        // TODO(spike): bind Shizuku UserService, stream `getevent -l $node`,
        //   and call onLine() per row. Requires Shizuku installed + permission.
    }

    override fun stop() {
        // TODO(spike): unbind the UserService.
    }

    internal fun onLine(line: String) {
        parseGetEventLine(line)?.let { _state.value = it }
    }

    companion object {
        /**
         * Map one `getevent -l` row to a hinge transition, or null if irrelevant.
         * Columns look like:  "EV_KEY       KEY_F12              DOWN".
         * Correct the codes here once the spike confirms what this unit reports.
         */
        fun parseGetEventLine(line: String): HingeState? {
            val cols = line.trim().split(Regex("\\s+"))
            if (cols.size < 3 || cols[0] != "EV_KEY") return null
            return when (cols[1]) {
                "KEY_F12" -> when (cols[2]) {
                    "DOWN" -> HingeState.CLOSED
                    "UP" -> HingeState.OPEN
                    else -> null
                }
                "KEY_F9" -> if (cols[2] == "DOWN") HingeState.OPEN else null
                else -> null
            }
        }
    }
}
