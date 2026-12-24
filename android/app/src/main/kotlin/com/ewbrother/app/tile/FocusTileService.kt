package com.ewbrother.app.tile

import android.annotation.SuppressLint
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import com.ewbrother.app.data.Keys
import com.ewbrother.app.data.Store
import com.ewbrother.app.notify.FocusTimer
import com.ewbrother.app.notify.Notifier

/** Quick Settings tile: starts a focus session of the last used length; while one runs, opens it. */
class FocusTileService : TileService() {

    override fun onStartListening() {
        super.onStartListening()
        render()
    }

    override fun onClick() {
        super.onClick()
        val store = Store(this)
        if (store.timer() != null) {
            if (isLocked) unlockAndRun { openFocus() } else openFocus()
            return
        }
        val app = applicationContext
        Store.runIo {
            FocusTimer.start(app, store.get(Keys.TIMER_MINUTES).toIntOrNull() ?: 25, null)
            Handler(Looper.getMainLooper()).post { render() }
        }
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    @Suppress("DEPRECATION")
    private fun openFocus() {
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(Notifier.openFocus(this))
        } else {
            startActivityAndCollapse(Notifier.focusIntent(this))
        }
    }

    private fun render() {
        val tile = qsTile ?: return
        val store = Store(this)
        val t = store.timer()
        tile.state = if (t != null) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        val detail = if (t != null) "till ${Notifier.clock(t.end)}" else "${store.get(Keys.TIMER_MINUTES)} min"
        if (Build.VERSION.SDK_INT >= 29) {
            tile.label = if (t?.isBreak == true) "Break" else "Focus"
            tile.subtitle = detail
        } else {
            tile.label = if (t?.isBreak == true) "Break $detail" else "Focus $detail"
        }
        tile.updateTile()
    }
}
