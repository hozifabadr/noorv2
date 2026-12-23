package com.sadaqa.noor.nativeadhan;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

public final class AdhanStopReceiver extends BroadcastReceiver {
    static final String STOP = "com.sadaqa.noor.nativeadhan.STOP";

    @Override
    public void onReceive(Context context, Intent intent) {
        if (STOP.equals(intent.getAction())) {
            AdhanPlaybackService.stopCurrent(context, intent.getIntExtra("id", -1));
        }
    }
}
