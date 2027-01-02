package com.sadaqa.noor.nativeadhan;

import android.content.Context;
import android.media.AudioManager;
import android.os.Bundle;
import android.util.Log;
import com.ryanheise.audioservice.AudioServiceActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import java.util.List;

/** Retains audio_service's engine and adds the native prayer-alarm bridge. */
public final class NoorActivity extends AudioServiceActivity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        // Volume buttons adjust adhan and recitation while the app is open.
        setVolumeControlStream(AudioManager.STREAM_MUSIC);
    }

    @Override
    public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        final Context app = getApplicationContext();
        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(),
                "com.sadaqa.noor/adhan").setMethodCallHandler((call, result) -> {
            try {
                switch (call.method) {
                    case "sync":
                        List<?> plan = call.argument("plan");
                        Boolean force = call.argument("force");
                        result.success(AdhanScheduler.sync(app, plan, Boolean.TRUE.equals(force)));
                        break;
                    case "salawat":
                        Integer minutes = call.argument("minutes");
                        List<?> quiet = call.argument("quiet");
                        result.success(AdhanScheduler.salawat(app,
                                minutes == null ? 0 : minutes, quiet));
                        break;
                    case "test":
                        result.success(AdhanScheduler.test(app, call.arguments));
                        break;
                    case "isPlaying":
                        result.success(AdhanPlaybackService.isActive());
                        break;
                    case "channelEnabled":
                        result.success(AdhanPlaybackService.notificationsAllowed(app));
                        break;
                    default:
                        result.notImplemented();
                }
            } catch (Exception error) {
                Log.e("NoorAdhan", "Native alarm bridge", error);
                result.error("adhan_native", error.getMessage(), null);
            }
        });
    }
}
