package com.sadaqa.noor.nativeadhan;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.ContentResolver;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.content.res.AssetFileDescriptor;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.media.AudioRecordingConfiguration;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.PowerManager;
import android.util.Log;
import java.io.File;
import java.io.FileInputStream;

/** Foreground playback is independent of the notification's sound and the
 * Flutter Activity. Expanding the notification shade never stops this player. */
public final class AdhanPlaybackService extends Service {
    private static final String CHANNEL = "noor_adhan_playback_v1";
    private static final String FALLBACK_CHANNEL = "noor_adhan_fallback_v1";
    private static final int NOTIFICATION_ID = 729100;
    // Full adhan uses the media stream so the phone's volume buttons change it.
    private static final AudioAttributes ATTRIBUTES = new AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
            .build();
    // The notification-only fallback keeps the alarm stream.
    private static final AudioAttributes FALLBACK_ATTRIBUTES = new AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
            .build();
    private static int activeId = -1;
    private static boolean activeDhikr;
    private Intent playing;
    private MediaPlayer player;
    private AudioManager audio;
    private AudioFocusRequest focusRequest;
    private boolean hasFocus;
    private boolean prepared;
    private boolean resumedOnFocus;
    private boolean foreground;

    static boolean isActive() { return activeId >= 0; }
    static boolean isAdhanActive() { return activeId >= 0 && !activeDhikr; }

    /** Adhkar recordings share this player with the adhan. */
    static boolean isDhikr(Intent request) {
        String raw = request.getStringExtra("raw");
        return raw != null && (raw.startsWith("dhikr_") || isSalawat(request));
    }

    private static boolean isSalawat(Intent request) {
        return "salawat".equals(request.getStringExtra("raw"));
    }

    /** The recording inside the app. An adhan whose download is missing is
     * heard as the Madinah adhan, never as silence. */
    private static int soundResource(Context c, Intent request) {
        String raw = request.getStringExtra("raw");
        int id = c.getResources().getIdentifier(raw, "raw", c.getPackageName());
        if (id == 0 && raw != null && raw.endsWith("_adhan")) {
            id = c.getResources().getIdentifier("madinah_adhan", "raw", c.getPackageName());
        }
        return id;
    }

    /** Ringing, in a phone call or in an internet call. Needs no permission. */
    static boolean inCall(Context c) {
        AudioManager manager = (AudioManager)c.getSystemService(Context.AUDIO_SERVICE);
        return manager != null && manager.getMode() > AudioManager.MODE_NORMAL;
    }

    /** Some app is recording from the microphone. Needs no permission;
     * Android 7 and later. */
    static boolean isRecording(Context c) {
        if (Build.VERSION.SDK_INT < 24) return false;
        AudioManager manager = (AudioManager)c.getSystemService(Context.AUDIO_SERVICE);
        if (manager == null) return false;
        for (AudioRecordingConfiguration one : manager.getActiveRecordingConfigurations()) {
            // A recorder the system has muted in the background does not count.
            if (Build.VERSION.SDK_INT < 29 || !one.isClientSilenced()) return true;
        }
        return false;
    }

    /** In a call, while recording, or with the phone on silent or vibrate,
     * nothing sounds. */
    static boolean mustBeQuiet(Context c) {
        AudioManager manager = (AudioManager)c.getSystemService(Context.AUDIO_SERVICE);
        return inCall(c) || isRecording(c) || (manager != null
                && manager.getRingerMode() != AudioManager.RINGER_MODE_NORMAL);
    }

    /** A silent notification that stays after the recording has finished. */
    static void showReminder(Context c, Intent request) {
        if (!notificationsAllowed(c)) return;
        Notification.Builder b = builder(c, CHANNEL).setSmallIcon(icon(c))
                .setContentTitle(request.getStringExtra("title"))
                .setContentText(request.getStringExtra("body"))
                .setAutoCancel(true).setSound(null);
        Intent launch = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
        if (launch != null) {
            b.setContentIntent(PendingIntent.getActivity(c, 729101, launch,
                    PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        }
        try { manager(c).notify(request.getIntExtra("id", NOTIFICATION_ID), b.build()); }
        catch (RuntimeException e) { Log.w("NoorAdhan", "Reminder notification", e); }
    }

    /** A prayer time without the adhan: the phone's own notification sound,
     * or silence during a call or a recording. */
    static void showPrayer(Context c, Intent request) {
        if (inCall(c) || isRecording(c)) { showReminder(c, request); return; }
        String channel = "noor_prayers_native_v1";
        if (Build.VERSION.SDK_INT >= 26) {
            manager(c).createNotificationChannel(new NotificationChannel(channel,
                    "مواقيت الصلاة", NotificationManager.IMPORTANCE_HIGH));
        }
        Notification.Builder b = builder(c, channel).setSmallIcon(icon(c))
                .setContentTitle(request.getStringExtra("title"))
                .setContentText(request.getStringExtra("body"))
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_SOUND)
                .setAutoCancel(true);
        Intent launch = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
        if (launch != null) {
            b.setContentIntent(PendingIntent.getActivity(c, 729101, launch,
                    PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        }
        try { manager(c).notify(request.getIntExtra("id", NOTIFICATION_ID), b.build()); }
        catch (RuntimeException e) { Log.w("NoorAdhan", "Prayer notification", e); }
    }

    static void stopCurrent(Context context, int id) {
        if (id >= 0 && id == activeId) {
            context.stopService(new Intent(context, AdhanPlaybackService.class));
        }
    }

    private static NotificationManager manager(Context c) {
        return (NotificationManager)c.getSystemService(Context.NOTIFICATION_SERVICE);
    }

    private static int icon(Context c) {
        int icon = c.getResources().getIdentifier("ic_notification", "drawable", c.getPackageName());
        return icon == 0 ? android.R.drawable.ic_lock_idle_alarm : icon;
    }

    private static void createChannel(Context c) {
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel channel = new NotificationChannel(CHANNEL,
                    "الأذان والأذكار بزر إيقاف", NotificationManager.IMPORTANCE_HIGH);
            // The MP3 is played by MediaPlayer, not the notification ringtone.
            channel.setSound(null, null);
            channel.enableVibration(false);
            channel.setDescription("إشعار ثابت أثناء الأذان أو الأذكار مع زر إيقاف الصوت");
            manager(c).createNotificationChannel(channel);
        }
    }

    static boolean notificationsAllowed(Context c) {
        createChannel(c);
        NotificationManager nm = manager(c);
        if (Build.VERSION.SDK_INT >= 24 && !nm.areNotificationsEnabled()) return false;
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel channel = nm.getNotificationChannel(CHANNEL);
            return channel != null && channel.getImportance() != NotificationManager.IMPORTANCE_NONE;
        }
        return true;
    }

    private static Notification.Builder builder(Context c, String channel) {
        return Build.VERSION.SDK_INT >= 26 ? new Notification.Builder(c, channel) : new Notification.Builder(c);
    }

    private Notification notification(Intent request) {
        int id = request.getIntExtra("id", -1);
        Intent stop = new Intent(this, AdhanStopReceiver.class)
                .setAction(AdhanStopReceiver.STOP).putExtra("id", id);
        PendingIntent stopPI = PendingIntent.getBroadcast(this, id, stop,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        boolean dhikr = isDhikr(request);
        Notification.Builder b = builder(this, CHANNEL)
                .setSmallIcon(icon(this))
                .setContentTitle(request.getStringExtra("title"))
                .setContentText(dhikr ? request.getStringExtra("body")
                        : "الأذان يعمل الآن • اخفض الصوت أو اضغط إيقاف الأذان")
                .setStyle(new Notification.BigTextStyle().bigText(dhikr ? request.getStringExtra("body")
                        : "الأذان يعمل الآن. لإيقافه اضغط زر خفض الصوت في الهاتف أو الزر الموجود بالأسفل."))
                .setOngoing(true)
                .setAutoCancel(false)
                .setOnlyAlertOnce(true)
                .setCategory(Notification.CATEGORY_ALARM)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setPriority(Notification.PRIORITY_HIGH)
                .setSound(null);
        // The interval salawat lasts two seconds: no stop button on it.
        if (!isSalawat(request)) {
            b.addAction(new Notification.Action.Builder(android.R.drawable.ic_media_pause,
                    dhikr ? "إيقاف الصوت" : "إيقاف الأذان", stopPI).build());
        }
        Intent launch = getPackageManager().getLaunchIntentForPackage(getPackageName());
        if (launch != null) {
            b.setContentIntent(PendingIntent.getActivity(this, 729101, launch,
                    PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        }
        return b.build();
    }

    /** If the OS refuses a foreground service, preserve the prayer alert.
     * This is the system notification fallback, not the controllable player. */
    static void fallback(Context c, Intent request) {
        if (!notificationsAllowed(c)) return;
        // Nothing may sound over a call or on a silenced phone.
        if (mustBeQuiet(c)) { showReminder(c, request); return; }
        int raw = soundResource(c, request);
        // A downloaded reminder has no copy inside the app.
        if (raw == 0) { showReminder(c, request); return; }
        Uri sound = Uri.parse(ContentResolver.SCHEME_ANDROID_RESOURCE + "://" + c.getPackageName() + "/" + raw);
        // Separate channel per recording; notification channel sounds are immutable.
        String channel = FALLBACK_CHANNEL + "_" + c.getResources().getResourceEntryName(raw);
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel n = new NotificationChannel(channel, isDhikr(request) ? "تنبيه الأذكار الاحتياطي" : "تنبيه الصلاة الاحتياطي", NotificationManager.IMPORTANCE_HIGH);
            n.setSound(sound, FALLBACK_ATTRIBUTES);
            manager(c).createNotificationChannel(n);
        }
        Notification.Builder b = builder(c, channel).setSmallIcon(icon(c))
                .setContentTitle(request.getStringExtra("title"))
                .setContentText(isDhikr(request) ? request.getStringExtra("body")
                        : "تعذر تشغيل المشغل الكامل؛ هذا تنبيه الصلاة الاحتياطي")
                .setCategory(Notification.CATEGORY_ALARM)
                .setPriority(Notification.PRIORITY_HIGH)
                .setAutoCancel(true).setSound(sound, FALLBACK_ATTRIBUTES);
        try { manager(c).notify(request.getIntExtra("id", NOTIFICATION_ID), b.build()); }
        catch (RuntimeException e) { Log.w("NoorAdhan", "Fallback notification", e); }
    }

    @Override public IBinder onBind(Intent intent) { return null; }

    @Override
    public int onStartCommand(Intent request, int flags, int startId) {
        if (request == null || request.getIntExtra("id", -1) < 0) {
            stopSelf();
            return START_NOT_STICKY;
        }
        releasePlayer();
        // The adhan replaces a playing reminder: keep that reminder visible.
        if (activeDhikr && activeId >= 0 && playing != null) showReminder(this, playing);
        playing = request;
        activeId = request.getIntExtra("id", -1);
        activeDhikr = isDhikr(request);
        createChannel(this);
        try {
            Notification note = notification(request);
            // Promote immediately before preparing the audio or requesting focus.
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(NOTIFICATION_ID, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK);
            } else {
                startForeground(NOTIFICATION_ID, note);
            }
            foreground = true;
            if (!notificationsAllowed(this)) { stopSelf(); return START_NOT_STICKY; }
            String path = request.getStringExtra("file");
            File file = path == null || path.isEmpty() ? null : new File(path);
            boolean downloaded = file != null && file.isFile();
            int raw = downloaded ? 0 : soundResource(this, request);
            if (!downloaded && raw == 0) throw new IllegalStateException("Missing adhan asset");
            audio = (AudioManager)getSystemService(AUDIO_SERVICE);
            // In a call, while recording or on a silenced phone they are a
            // silent notification.
            if (mustBeQuiet(this)) { silence(request); return START_NOT_STICKY; }
            // The short salawat only lowers a running recitation.
            if (!requestFocus(isSalawat(request)
                    ? AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
                    : AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)) {
                if (isDhikr(request)) {
                    // Recorded reminders stay silent during calls.
                    showReminder(this, request);
                    stopSelf();
                    return START_NOT_STICKY;
                }
                // Respect calls, other exclusive audio, and system focus rules.
                fallback(this, request);
                stopSelf();
                return START_NOT_STICKY;
            }
            final MediaPlayer current = new MediaPlayer();
            player = current;
            current.setAudioAttributes(ATTRIBUTES);
            current.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK);
            current.setLooping(false);
            if (downloaded) {
                try (FileInputStream in = new FileInputStream(file)) {
                    current.setDataSource(in.getFD());
                }
            } else {
                try (AssetFileDescriptor afd = getResources().openRawResourceFd(raw)) {
                    if (afd == null) throw new IllegalStateException("Adhan resource could not be opened");
                    current.setDataSource(afd.getFileDescriptor(), afd.getStartOffset(), afd.getLength());
                }
            }
            current.setOnPreparedListener(mp -> {
                if (player != mp) return;
                prepared = true;
                if (hasFocus) mp.start();
            });
            current.setOnCompletionListener(mp -> {
                if (player != mp) return;
                if (isDhikr(request)) showReminder(this, request);
                stopSelf();
            });
            current.setOnErrorListener((mp, what, extra) -> {
                if (player == mp) {
                    Log.e("NoorAdhan", "Player error " + what + "/" + extra);
                    fallback(this, request);
                    stopSelf();
                }
                return true;
            });
            current.prepareAsync();
            // The interval salawat lasts two seconds: nothing to stop.
            if (!isSalawat(request)) watchVolume();
        } catch (Exception error) {
            Log.e("NoorAdhan", "Adhan playback", error);
            fallback(this, request);
            stopSelf();
        }
        return START_NOT_STICKY;
    }

    // One press of "volume down", or turning the phone to silent or vibrate,
    // stops the sound. The keys may move any of these streams.
    private static final int[] STREAMS = {AudioManager.STREAM_MUSIC,
            AudioManager.STREAM_RING, AudioManager.STREAM_NOTIFICATION,
            AudioManager.STREAM_ALARM};
    private final int[] volumes = new int[STREAMS.length];
    private int ringer;

    private final Runnable volumeCheck = new Runnable() {
        @Override public void run() {
            if (player == null || playing == null || audio == null) return;
            // A recording started while the sound plays stops it too.
            if (turnedDown() || isRecording(AdhanPlaybackService.this)) {
                silence(playing);
                return;
            }
            handler.postDelayed(this, 300);
        }
    };

    /** Compares with the last look, so raising and then lowering counts too. */
    private boolean turnedDown() {
        boolean down = false;
        for (int i = 0; i < STREAMS.length; i++) {
            int now = audio.getStreamVolume(STREAMS[i]);
            if (now < volumes[i]) down = true;
            volumes[i] = now;
        }
        int mode = audio.getRingerMode();
        if (mode < ringer) down = true;
        ringer = mode;
        return down;
    }

    private void watchVolume() {
        handler.removeCallbacks(volumeCheck);
        for (int i = 0; i < STREAMS.length; i++) volumes[i] = audio.getStreamVolume(STREAMS[i]);
        ringer = audio.getRingerMode();
        handler.postDelayed(volumeCheck, 300);
    }

    private void silence(Intent request) {
        showReminder(this, request);
        stopSelf();
    }

    // The audio mode can change just after the focus does, so look again.
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable callCheck = () -> {
        if (playing != null && activeId >= 0 && inCall(this)) silence(playing);
    };

    // A short competing sound pauses and later resumes playback; a call ends it.
    // The notification drawer does not change audio focus.
    private final AudioManager.OnAudioFocusChangeListener focusChange = change -> {
        if (change != AudioManager.AUDIOFOCUS_GAIN && playing != null && inCall(this)) {
            hasFocus = false;
            silence(playing);
        } else if (change == AudioManager.AUDIOFOCUS_GAIN) {
            hasFocus = true;
            if (player != null && prepared && resumedOnFocus) {
                try { player.start(); } catch (IllegalStateException ignored) {}
            }
            resumedOnFocus = false;
        } else if (change == AudioManager.AUDIOFOCUS_LOSS) {
            hasFocus = false;
            stopSelf();
        } else if (change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT
                || change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK) {
            hasFocus = false;
            resumedOnFocus = true;
            if (player != null && prepared) {
                try { if (player.isPlaying()) player.pause(); } catch (IllegalStateException ignored) {}
            }
            handler.postDelayed(callCheck, 1500);
        }
    };

    private boolean requestFocus(int gain) {
        if (audio == null) return false;
        int result;
        if (Build.VERSION.SDK_INT >= 26) {
            focusRequest = new AudioFocusRequest.Builder(gain)
                    .setAudioAttributes(ATTRIBUTES).setWillPauseWhenDucked(true)
                    .setOnAudioFocusChangeListener(focusChange).build();
            result = audio.requestAudioFocus(focusRequest);
        } else {
            result = audio.requestAudioFocus(focusChange, AudioManager.STREAM_MUSIC, gain);
        }
        hasFocus = result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED;
        return hasFocus;
    }

    private void releasePlayer() {
        handler.removeCallbacks(callCheck);
        handler.removeCallbacks(volumeCheck);
        MediaPlayer old = player;
        player = null;
        prepared = false;
        resumedOnFocus = false;
        if (old != null) {
            try { old.release(); } catch (RuntimeException ignored) {}
        }
        if (audio != null) {
            if (Build.VERSION.SDK_INT >= 26 && focusRequest != null) audio.abandonAudioFocusRequest(focusRequest);
            else audio.abandonAudioFocus(focusChange);
        }
        focusRequest = null;
        hasFocus = false;
        audio = null;
    }

    @Override
    public void onDestroy() {
        activeId = -1;
        releasePlayer();
        if (foreground) {
            if (Build.VERSION.SDK_INT >= 24) stopForeground(STOP_FOREGROUND_REMOVE);
            else stopForeground(true);
        }
        super.onDestroy();
    }
}
