package com.sadaqa.noor.nativeadhan;

import android.Manifest;
import android.app.Activity;
import android.content.pm.PackageManager;
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.WindowManager;
import io.flutter.plugin.common.MethodChannel;
import java.util.Arrays;

/** Records the microphone while the user recites and hands the sound to the
 * app, which recognizes it on the phone. 16 kHz, mono, 16-bit. */
final class SpeechBridge {
    static final int PERMISSION_REQUEST = 4101;
    private static final int RATE = 16000;
    private static final int CHUNK = RATE / 10 * 2;

    private final Activity activity;
    private final MethodChannel channel;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private MethodChannel.Result waiting;
    private volatile boolean active;
    private Thread thread;

    SpeechBridge(Activity activity, MethodChannel channel) {
        this.activity = activity;
        this.channel = channel;
    }

    /** Answers "ok", "unavailable" or "denied". */
    void start(MethodChannel.Result result) {
        if (Build.VERSION.SDK_INT >= 23 && activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO)
                != PackageManager.PERMISSION_GRANTED) {
            if (waiting != null) waiting.success("denied");
            waiting = result;
            activity.requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, PERMISSION_REQUEST);
            return;
        }
        result.success(begin() ? "ok" : "unavailable");
    }

    void onPermission(int[] grants) {
        MethodChannel.Result result = waiting;
        waiting = null;
        if (result == null) return;
        if (grants.length > 0 && grants[0] == PackageManager.PERMISSION_GRANTED) {
            result.success(begin() ? "ok" : "unavailable");
        } else {
            result.success("denied");
        }
    }

    private boolean begin() {
        stop();
        final AudioRecord recorder;
        try {
            int minimum = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT);
            recorder = new AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, RATE,
                    AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT,
                    Math.max(minimum, CHUNK * 4));
            if (recorder.getState() != AudioRecord.STATE_INITIALIZED) {
                recorder.release();
                return false;
            }
            recorder.startRecording();
        } catch (RuntimeException e) {
            Log.e("NoorSpeech", "Start recording", e);
            return false;
        }
        active = true;
        // The screen must not sleep while the user is reciting.
        activity.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        thread = new Thread(() -> read(recorder), "noor-mic");
        thread.start();
        return true;
    }

    private void read(AudioRecord recorder) {
        final Thread mine = Thread.currentThread();
        byte[] buffer = new byte[CHUNK];
        try {
            while (active && thread == mine) {
                int count = recorder.read(buffer, 0, buffer.length);
                if (count < 0) {
                    handler.post(() -> { if (active && thread == mine) fail(3); });
                    break;
                }
                if (count == 0) continue;
                final byte[] chunk = Arrays.copyOf(buffer, count);
                handler.post(() -> { if (thread == mine) channel.invokeMethod("pcm", chunk); });
            }
        } finally {
            try {
                recorder.stop();
            } catch (RuntimeException e) {
                Log.w("NoorSpeech", "Stop recording", e);
            }
            recorder.release();
        }
    }

    /** Waits for the recorder, so all sound arrives before this returns. */
    void stop() {
        active = false;
        activity.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        Thread old = thread;
        if (old == null) return;
        try {
            old.join(500);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }

    /** The app left the screen: stop, and let the page know. */
    void interrupt() {
        if (!active) return;
        stop();
        channel.invokeMethod("stopped", 0);
    }

    private void fail(int error) {
        stop();
        channel.invokeMethod("stopped", error);
    }
}
