package com.turtleslowi.spenonly;

import android.app.Activity;
import android.os.Bundle;

public class ToggleActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        TouchController.toggle(this);
        finish();
    }
}
