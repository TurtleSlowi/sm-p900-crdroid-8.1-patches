package com.turtleslowi.spenonly;

import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;

public class SPenTileService extends TileService {
    @Override
    public void onStartListening() {
        super.onStartListening();
        updateTileState(TouchController.isSPenOnlyActive());
    }

    @Override
    public void onClick() {
        super.onClick();
        boolean active = TouchController.toggle(this);
        updateTileState(active);
    }

    private void updateTileState(boolean sPenOnlyActive) {
        Tile tile = getQsTile();
        if (tile == null) return;
        tile.setState(sPenOnlyActive ? Tile.STATE_ACTIVE : Tile.STATE_INACTIVE);
        tile.setLabel(sPenOnlyActive ? "S-Pen Only: ON" : "S-Pen Only");
        tile.updateTile();
    }
}
