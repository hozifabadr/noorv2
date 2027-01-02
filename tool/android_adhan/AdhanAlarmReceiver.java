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
        if (AdhanScheduler.SALAWAT.equals(intent.getAction())) {
            salawat(context);
            return;
        }
        if (!AdhanScheduler.FIRE.equals(intent.getAction())) return;
        JSONObject alarm = AdhanScheduler.take(context, intent);
        if (alarm == null || !AdhanPlaybackService.notificationsAllowed(context)) return;
        Intent playback = new Intent(context, AdhanPlaybackService.class)
                .putExtra("id", alarm.optInt("id"))
                .putExtra("raw", alarm.optString("raw"))
                .putExtra("file", alarm.optString("file"))
                .putExtra("title", alarm.optString("title"))
                .putExtra("body", alarm.optString("body"));
        if ("default".equals(alarm.optString("raw"))) {
            AdhanPlaybackService.showPrayer(context, playback);
            return;
        }
        // A recorded reminder never interrupts a sound already playing.
        if (AdhanPlaybackService.isDhikr(playback) && AdhanPlaybackService.isActive()) {
            AdhanPlaybackService.showReminder(context, playback);
            return;
        }
        start(context, playback);
    }

    private static void salawat(Context context) {
        if (!AdhanScheduler.nextSalawat(context)
                || !AdhanPlaybackService.notificationsAllowed(context)) return;
        // A late alarm may land just after an adhan: nothing then.
        long now = System.currentTimeMillis();
        if (AdhanScheduler.afterAdhan(context, now) != now) return;
        Intent playback = new Intent(context, AdhanPlaybackService.class)
                .putExtra("id", AdhanScheduler.SALAWAT_ID)
                .putExtra("raw", "salawat")
                .putExtra("title", "الصلاة على النبي ﷺ")
                .putExtra("body", "صلِّ على محمد ﷺ");
        if (AdhanPlaybackService.isActive()) {
            AdhanPlaybackService.showReminder(context, playback);
            return;
        }
        start(context, playback);
    }

    private static void start(Context context, Intent playback) {
        try {
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(playback);
            else context.startService(playback);
        } catch (RuntimeException error) {
            Log.e("NoorAdhan", "Could not start foreground playback", error);
            AdhanPlaybackService.fallback(context, playback);
        }
    }
}
