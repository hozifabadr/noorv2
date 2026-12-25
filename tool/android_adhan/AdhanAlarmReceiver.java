package com.sadaqa.noor.nativeadhan;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.util.Log;
import org.json.JSONObject;

public final class AdhanAlarmReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        if (!AdhanScheduler.FIRE.equals(intent.getAction())) return;
        JSONObject alarm = AdhanScheduler.take(context, intent);
        if (alarm == null || !AdhanPlaybackService.notificationsAllowed(context)) return;
        Intent playback = new Intent(context, AdhanPlaybackService.class)
                .putExtra("id", alarm.optInt("id"))
                .putExtra("raw", alarm.optString("raw"))
                .putExtra("title", alarm.optString("title"))
                .putExtra("body", alarm.optString("body"));
        // A dhikr reminder never interrupts the adhan; show it without sound.
        if (AdhanPlaybackService.isDhikr(playback) && AdhanPlaybackService.isAdhanActive()) {
            AdhanPlaybackService.showReminder(context, playback);
            return;
        }
        try {
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(playback);
            else context.startService(playback);
        } catch (RuntimeException error) {
            Log.e("NoorAdhan", "Could not start foreground playback", error);
            AdhanPlaybackService.fallback(context, playback);
        }
    }
}
