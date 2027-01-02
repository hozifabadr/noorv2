package com.sadaqa.noor.nativeadhan;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import android.util.Log;
import org.json.JSONArray;
import org.json.JSONObject;
import java.io.File;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** Android-only exact prayer alarms. The persisted ledger survives reboot.
 * Other reminders and iOS continue to use flutter_local_notifications. */
final class AdhanScheduler {
    static final String FIRE = "com.sadaqa.noor.nativeadhan.FIRE";
    static final int TEST_ID = 729000;
    static final String SALAWAT = "com.sadaqa.noor.nativeadhan.SALAWAT";
    static final int SALAWAT_ID = 729001;
    private static final String SALAWAT_MINUTES = "salawatMinutes";
    private static final String SALAWAT_AT = "salawatAt";
    private static final String SALAWAT_QUIET = "salawatQuiet";
    // The interval salawat is quiet from an adhan until this long after it.
    private static final long QUIET = 30 * 60 * 1000L;
    private static final String STORE = "noor_native_adhan_v1";
    private static final String KEY = "alarms";
    private static final long MAX_LATE = 15 * 60 * 1000L;

    private AdhanScheduler() {}

    static boolean canSchedule(Context c) {
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        return am != null && (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms());
    }

    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(STORE, Context.MODE_PRIVATE);
    }

    private static LinkedHashMap<Integer, JSONObject> load(Context c) {
        LinkedHashMap<Integer, JSONObject> out = new LinkedHashMap<>();
        try {
            JSONArray rows = new JSONArray(prefs(c).getString(KEY, "[]"));
            for (int i = 0; i < rows.length(); i++) {
                JSONObject row = rows.getJSONObject(i);
                out.put(row.getInt("id"), row);
            }
        } catch (Exception e) {
            Log.e("NoorAdhan", "Read native alarms", e);
        }
        return out;
    }

    private static void save(Context c, Map<Integer, JSONObject> rows) {
        JSONArray json = new JSONArray();
        for (JSONObject row : rows.values()) json.put(row);
        if (!prefs(c).edit().putString(KEY, json.toString()).commit()) {
            throw new IllegalStateException("Could not save prayer alarms");
        }
    }

    private static JSONObject validated(Context c, Object input) throws Exception {
        if (!(input instanceof Map)) throw new IllegalArgumentException("Invalid alarm");
        Map<?, ?> map = (Map<?, ?>) input;
        int id = ((Number)map.get("id")).intValue();
        long at = ((Number)map.get("at")).longValue();
        if (!(id == TEST_ID || (id >= 720000 && id < 729000)
                || (id >= 730000 && id < 734000))) {
            throw new IllegalArgumentException("Invalid prayer alarm ID");
        }
        String raw = (String)map.get("raw");
        // A downloaded adhan comes with the path of its file.
        String file = map.get("file") instanceof String ? (String)map.get("file") : "";
        boolean downloaded = !file.isEmpty() && new File(file).isFile();
        if (raw == null || (!"default".equals(raw) && (!raw.matches("(madinah_fajr|(madinah|makkah|naqshbandi|rifaat|minshawi|banna|abdulbasit|husary|athb|athb2|khattab)_adhan|dhikr_([123]|jumuah|ward|iqama|salawat(_[0-9]+)?))")
                || (!downloaded && c.getResources().getIdentifier(raw, "raw", c.getPackageName()) == 0)))) {
            throw new IllegalArgumentException("Missing adhan recording");
        }
        String title = (String)map.get("title");
        String body = (String)map.get("body");
        String payload = (String)map.get("payload");
        if (title == null || body == null || payload == null) throw new IllegalArgumentException("Invalid alarm metadata");
        return new JSONObject().put("id", id).put("at", at).put("raw", raw)
                .put("title", title).put("body", body).put("payload", payload)
                .put("file", file);
    }

    private static PendingIntent pending(Context c, int id, String payload, int flags) {
        Intent intent = new Intent(c, AdhanAlarmReceiver.class).setAction(FIRE)
                .putExtra("id", id).putExtra("payload", payload);
        return PendingIntent.getBroadcast(c, id, intent, flags | PendingIntent.FLAG_IMMUTABLE);
    }

    private static void cancel(Context c, int id) {
        PendingIntent pi = pending(c, id, "", PendingIntent.FLAG_NO_CREATE);
        if (pi == null) return;
        AlarmManager am = (AlarmManager)c.getSystemService(Context.ALARM_SERVICE);
        if (am != null) am.cancel(pi);
        pi.cancel();
    }

    /** Prayers and salawat are booked like an alarm clock: the phone then
     * neither delays them while it sleeps nor spaces them out. */
    private static void book(Context c, long at, PendingIntent pi, boolean onTime) {
        AlarmManager am = (AlarmManager)c.getSystemService(Context.ALARM_SERVICE);
        if (onTime) {
            Intent launch = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
            PendingIntent show = launch == null ? null : PendingIntent.getActivity(c, 729102,
                    launch, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
            am.setAlarmClock(new AlarmManager.AlarmClockInfo(at, show), pi);
        } else if (Build.VERSION.SDK_INT >= 23) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
        } else {
            am.setExact(AlarmManager.RTC_WAKEUP, at, pi);
        }
    }

    private static boolean schedule(Context c, JSONObject row) {
        int id = row.optInt("id");
        long at = row.optLong("at");
        if (at <= System.currentTimeMillis() || !canSchedule(c)) return false;
        PendingIntent pi = pending(c, id, row.optString("payload"), PendingIntent.FLAG_UPDATE_CURRENT);
        try {
            String raw = row.optString("raw");
            book(c, at, pi, "default".equals(raw) || raw.endsWith("_adhan")
                    || raw.startsWith("madinah_fajr") || raw.startsWith("dhikr_salawat")
                    || "dhikr_iqama".equals(raw));
            return true;
        } catch (RuntimeException e) {
            pi.cancel();
            Log.e("NoorAdhan", "Schedule " + id, e);
            return false;
        }
    }

    private static List<Map<String, Object>> report(Map<Integer, JSONObject> list) {
        List<Map<String, Object>> result = new ArrayList<>();
        for (JSONObject row : list.values()) {
            if (row.optLong("at") <= System.currentTimeMillis()) continue;
            Map<String, Object> item = new LinkedHashMap<>();
            item.put("id", row.optInt("id"));
            item.put("payload", row.optString("payload"));
            result.add(item);
        }
        return result;
    }

    /** Called on the main thread, like the broadcast receivers. Preserve a
     * test alarm separately so reopening the app cannot erase a running test. */
    static List<Map<String, Object>> sync(Context c, List<?> input, boolean force) throws Exception {
        LinkedHashMap<Integer, JSONObject> old = load(c);
        LinkedHashMap<Integer, JSONObject> desired = new LinkedHashMap<>();
        if (canSchedule(c)) {
            if (input != null) for (Object value : input) {
                try {
                    JSONObject row = validated(c, value);
                    if (row.optInt("id") != TEST_ID && row.optLong("at") > System.currentTimeMillis()) {
                        desired.put(row.optInt("id"), row);
                    }
                } catch (IllegalArgumentException e) {
                    Log.e("NoorAdhan", "Skipped alarm", e);
                }
            }
            JSONObject test = old.get(TEST_ID);
            if (test != null && test.optLong("at") > System.currentTimeMillis()) {
                desired.put(TEST_ID, test);
            }
        }
        LinkedHashMap<Integer, JSONObject> registered = new LinkedHashMap<>();
        for (Map.Entry<Integer, JSONObject> entry : old.entrySet()) {
            JSONObject next = desired.get(entry.getKey());
            if (next == null || !entry.getValue().optString("payload").equals(next.optString("payload"))) {
                cancel(c, entry.getKey());
            }
        }
        for (Map.Entry<Integer, JSONObject> entry : desired.entrySet()) {
            JSONObject prior = old.get(entry.getKey());
            JSONObject row = entry.getValue();
            boolean same = prior != null && prior.optString("payload").equals(row.optString("payload"));
            if ((!force && same && pending(c, entry.getKey(), "", PendingIntent.FLAG_NO_CREATE) != null)
                    || schedule(c, row)) {
                registered.put(entry.getKey(), row);
            }
        }
        try {
            save(c, registered);
        } catch (RuntimeException e) {
            for (int id : registered.keySet()) cancel(c, id);
            throw e;
        }
        return report(registered);
    }

    static boolean test(Context c, Object input) throws Exception {
        JSONObject row = validated(c, input);
        if (row.optInt("id") != TEST_ID) throw new IllegalArgumentException("Invalid test ID");
        LinkedHashMap<Integer, JSONObject> list = load(c);
        cancel(c, TEST_ID);
        list.remove(TEST_ID);
        boolean scheduled = schedule(c, row);
        if (scheduled) list.put(TEST_ID, row);
        try {
            save(c, list);
        } catch (RuntimeException e) {
            cancel(c, TEST_ID);
            throw e;
        }
        return scheduled;
    }

    private static PendingIntent salawatPending(Context c, int flags) {
        Intent intent = new Intent(c, AdhanAlarmReceiver.class).setAction(SALAWAT);
        return PendingIntent.getBroadcast(c, SALAWAT_ID, intent, flags | PendingIntent.FLAG_IMMUTABLE);
    }

    private static boolean scheduleSalawat(Context c, long at) {
        if (!canSchedule(c)) return false;
        try {
            book(c, at, salawatPending(c, PendingIntent.FLAG_UPDATE_CURRENT), true);
            prefs(c).edit().putLong(SALAWAT_AT, at).commit();
            return true;
        } catch (RuntimeException e) {
            Log.e("NoorAdhan", "Schedule salawat", e);
            return false;
        }
    }

    /** The same time, or the end of the adhan's quiet half hour. */
    static long afterAdhan(Context c, long at) {
        try {
            JSONArray times = new JSONArray(prefs(c).getString(SALAWAT_QUIET, "[]"));
            // In time order, so one pass is enough.
            for (int i = 0; i < times.length(); i++) {
                long adhan = times.getLong(i);
                if (at >= adhan && at < adhan + QUIET) at = adhan + QUIET;
            }
        } catch (Exception e) {
            Log.e("NoorAdhan", "Read prayer times", e);
        }
        return at;
    }

    /** The interval salawat reminder: one alarm that books the next one.
     * Zero minutes turns it off. Reopening the app keeps the running count. */
    static boolean salawat(Context c, int minutes, List<?> quiet) {
        JSONArray times = new JSONArray();
        if (quiet != null) for (Object value : quiet) {
            if (value instanceof Number) times.put(((Number)value).longValue());
        }
        prefs(c).edit().putString(SALAWAT_QUIET, times.toString()).commit();
        boolean raw = c.getResources().getIdentifier("salawat", "raw", c.getPackageName()) != 0;
        if (minutes <= 0 || !raw || !canSchedule(c)) {
            PendingIntent pi = salawatPending(c, PendingIntent.FLAG_NO_CREATE);
            if (pi != null) {
                AlarmManager am = (AlarmManager)c.getSystemService(Context.ALARM_SERVICE);
                if (am != null) am.cancel(pi);
                pi.cancel();
            }
            prefs(c).edit().remove(SALAWAT_MINUTES).remove(SALAWAT_AT).commit();
            return false;
        }
        long now = System.currentTimeMillis();
        // Book the same time again: some phones drop alarms when they close
        // an app, and setting it twice does not add a second one.
        long booked = prefs(c).getLong(SALAWAT_AT, 0);
        if (prefs(c).getInt(SALAWAT_MINUTES, 0) == minutes && booked > now) {
            return scheduleSalawat(c, afterAdhan(c, booked));
        }
        prefs(c).edit().putInt(SALAWAT_MINUTES, minutes).commit();
        return scheduleSalawat(c, afterAdhan(c, now + minutes * 60000L));
    }

    /** Books the next reminder. False if it was turned off meanwhile. */
    static boolean nextSalawat(Context c) {
        int minutes = prefs(c).getInt(SALAWAT_MINUTES, 0);
        if (minutes <= 0) return false;
        scheduleSalawat(c, afterAdhan(c, System.currentTimeMillis() + minutes * 60000L));
        return true;
    }

    /** Re-register only future alarms; never start a media service at boot. */
    static void restore(Context c) {
        if (!canSchedule(c)) return;
        // Alarms are lost at boot: start the salawat interval again.
        nextSalawat(c);
        LinkedHashMap<Integer, JSONObject> rows = load(c);
        LinkedHashMap<Integer, JSONObject> registered = new LinkedHashMap<>();
        for (Map.Entry<Integer, JSONObject> entry : rows.entrySet()) {
            if (schedule(c, entry.getValue())) registered.put(entry.getKey(), entry.getValue());
        }
        try { save(c, registered); }
        catch (RuntimeException e) { Log.e("NoorAdhan", "Restore alarms", e); }
    }

    /** Consume a matching alarm once. Ignore outdated or replaced alarms. */
    static JSONObject take(Context c, Intent intent) {
        int id = intent.getIntExtra("id", -1);
        LinkedHashMap<Integer, JSONObject> rows = load(c);
        JSONObject row = rows.get(id);
        if (row == null || !row.optString("payload").equals(intent.getStringExtra("payload"))) return null;
        long delta = System.currentTimeMillis() - row.optLong("at");
        if (delta < -5000L) return null;
        rows.remove(id);
        try { save(c, rows); }
        catch (RuntimeException e) { Log.e("NoorAdhan", "Consume alarm", e); }
        return delta <= MAX_LATE ? row : null;
    }
}
