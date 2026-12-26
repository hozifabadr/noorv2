package com.sadaqa.noor.nativeadhan;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.speech.RecognitionListener;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;
import android.util.Log;
import android.view.WindowManager;
import io.flutter.plugin.common.MethodChannel;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Map;

/** Keeps the phone's Arabic speech recognizer listening while the user
 * recites. It stops at every pause, so a new session follows each result. */
final class SpeechBridge implements RecognitionListener {
    static final int PERMISSION_REQUEST = 4101;
    private static final int MAX_FAILURES = 6;

    private final Activity activity;
    private final MethodChannel channel;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private SpeechRecognizer recognizer;
    private MethodChannel.Result waiting;
    private boolean active;
    private int failures;

    SpeechBridge(Activity activity, MethodChannel channel) {
        this.activity = activity;
        this.channel = channel;
    }

    /** Answers "ok", "unavailable" or "denied". */
    void start(MethodChannel.Result result) {
        if (!SpeechRecognizer.isRecognitionAvailable(activity)) {
            result.success("unavailable");
            return;
        }
        if (Build.VERSION.SDK_INT >= 23 && activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO)
                != PackageManager.PERMISSION_GRANTED) {
            if (waiting != null) waiting.success("denied");
            waiting = result;
            activity.requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, PERMISSION_REQUEST);
            return;
        }
        begin();
        result.success("ok");
    }

    void onPermission(int[] grants) {
        MethodChannel.Result result = waiting;
        waiting = null;
        if (result == null) return;
        if (grants.length > 0 && grants[0] == PackageManager.PERMISSION_GRANTED) {
            begin();
            result.success("ok");
        } else {
            result.success("denied");
        }
    }

    private void begin() {
        active = true;
        failures = 0;
        // The screen must not sleep while the user is reciting.
        activity.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        listen();
    }

    private final Runnable again = this::listen;

    private void listen() {
        if (!active) return;
        release();
        try {
            recognizer = SpeechRecognizer.createSpeechRecognizer(activity);
            recognizer.setRecognitionListener(this);
            Intent intent = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ar-SA")
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, "ar-SA")
                    .putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, activity.getPackageName())
                    .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                    .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                    .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 5000L)
                    .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 5000L);
            recognizer.startListening(intent);
        } catch (RuntimeException e) {
            Log.e("NoorSpeech", "Start listening", e);
            fail(SpeechRecognizer.ERROR_CLIENT);
        }
    }

    private void release() {
        SpeechRecognizer old = recognizer;
        recognizer = null;
        if (old == null) return;
        try {
            old.setRecognitionListener(null);
            old.cancel();
            old.destroy();
        } catch (RuntimeException e) {
            Log.w("NoorSpeech", "Release", e);
        }
    }

    void stop() {
        active = false;
        activity.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        handler.removeCallbacks(again);
        release();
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

    private void restart(long delay) {
        handler.removeCallbacks(again);
        handler.postDelayed(again, delay);
    }

    private void send(Bundle bundle, boolean last) {
        ArrayList<String> texts = bundle == null ? null
                : bundle.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
        Map<String, Object> data = new HashMap<>();
        data.put("text", texts == null || texts.isEmpty() ? "" : texts.get(0));
        data.put("final", last);
        channel.invokeMethod("heard", data);
    }

    @Override public void onPartialResults(Bundle partial) {
        if (active) send(partial, false);
    }

    @Override public void onResults(Bundle results) {
        if (!active) return;
        failures = 0;
        send(results, true);
        restart(50);
    }

    @Override public void onError(int error) {
        if (!active) return;
        // Silence or unclear speech is normal between verses.
        if (error == SpeechRecognizer.ERROR_NO_MATCH || error == SpeechRecognizer.ERROR_SPEECH_TIMEOUT) {
            send(null, true);
            restart(50);
        } else if ((error == SpeechRecognizer.ERROR_RECOGNIZER_BUSY || error == SpeechRecognizer.ERROR_CLIENT)
                && ++failures < MAX_FAILURES) {
            send(null, true);
            restart(400);
        } else {
            fail(error);
        }
    }

    @Override public void onReadyForSpeech(Bundle params) {}
    @Override public void onBeginningOfSpeech() {}
    @Override public void onRmsChanged(float level) {}
    @Override public void onBufferReceived(byte[] buffer) {}
    @Override public void onEndOfSpeech() {}
    @Override public void onEvent(int type, Bundle params) {}
}
