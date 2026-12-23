package com.sadaqa.noor.nativeadhan;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

public final class AdhanRestoreReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        String action = intent.getAction();
        if (Intent.ACTION_BOOT_COMPLETED.equals(action)
                || Intent.ACTION_MY_PACKAGE_REPLACED.equals(action)
                || "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED".equals(action)) {
            AdhanScheduler.restore(context);
        }
    }
}
