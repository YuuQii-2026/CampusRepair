package edu.campus.campus_repair;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.job.JobInfo;
import android.app.job.JobParameters;
import android.app.job.JobScheduler;
import android.app.job.JobService;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.TimeUnit;

/** Delivers unread work-order updates without keeping a Flutter engine running. */
public final class RepairNoticeJob extends JobService {
    private static final int PERIODIC_JOB = 4102;
    private static final int BACKGROUND_JOB = 4103;
    private static final int NOTICE_ID = 4104;
    private static final String CHANNEL_ID = "repair_work_orders";
    private static final String PREFS = "repair_system_notices";
    private static final String DEFAULT_SERVER = "http://10.0.2.2:3000";
    private static final int MAX_RESPONSE_BYTES = 1024 * 1024;

    private final Handler main = new Handler(Looper.getMainLooper());
    private final Map<Integer, Object> running = new HashMap<>();

    public static void schedulePeriodic(Context context) {
        schedule(context, PERIODIC_JOB);
    }

    public static void scheduleAfterBackground(Context context) {
        schedule(context, BACKGROUND_JOB);
    }

    private static void schedule(Context context, int id) {
        if (readSession(context) == null || !canNotify(context)) return;
        JobScheduler jobs = context.getSystemService(JobScheduler.class);
        if (jobs.getPendingJob(id) != null) return;

        JobInfo.Builder job = new JobInfo.Builder(id, new ComponentName(context, RepairNoticeJob.class))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY);
        if (id == PERIODIC_JOB) {
            job.setPeriodic(TimeUnit.MINUTES.toMillis(15)).setPersisted(true);
        } else {
            job.setMinimumLatency(TimeUnit.SECONDS.toMillis(30));
        }
        if (jobs.schedule(job.build()) != JobScheduler.RESULT_SUCCESS) {
            Log.w("RepairNoticeJob", "Android did not accept the notification check");
        }
    }

    public static void clear(Context context) {
        JobScheduler jobs = context.getSystemService(JobScheduler.class);
        jobs.cancel(PERIODIC_JOB);
        jobs.cancel(BACKGROUND_JOB);
        context.getSystemService(NotificationManager.class).cancel(NOTICE_ID);
    }

    @Override
    public boolean onStartJob(JobParameters params) {
        Session session = readSession(this);
        if (session == null || !canNotify(this)) return false;
        int jobId = params.getJobId();
        Object generation = new Object();
        running.put(jobId, generation);
        new Thread(() -> {
            JSONObject response = null;
            try {
                response = fetch(session);
            } catch (IOException | JSONException e) {
                Log.d("RepairNoticeJob", "Notification check unavailable");
            }
            JSONObject result = response;
            main.post(() -> {
                if (running.get(jobId) != generation) return;
                running.remove(jobId);
                try {
                    if (result != null && session.matches(readSession(this)) && canNotify(this)) {
                        postUnread(session, result);
                    }
                } catch (SecurityException e) {
                    Log.d("RepairNoticeJob", "Notification permission changed during the check");
                } finally {
                    jobFinished(params, false);
                }
            });
        }, "repair-notice-check").start();
        return true;
    }

    @Override
    public boolean onStopJob(JobParameters params) {
        running.remove(params.getJobId());
        return false;
    }

    private static boolean canNotify(Context context) {
        NotificationManager manager = context.getSystemService(NotificationManager.class);
        if (!manager.areNotificationsEnabled()) return false;
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel channel = manager.getNotificationChannel(CHANNEL_ID);
            return channel == null || channel.getImportance() != NotificationManager.IMPORTANCE_NONE;
        }
        return true;
    }

    private static Session readSession(Context context) {
        // The legacy Flutter SharedPreferences implementation stores these keys with the flutter. prefix.
        SharedPreferences prefs = context.getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE);
        String token = prefs.getString("flutter.token", null);
        String user = prefs.getString("flutter.user", null);
        String server = prefs.getString("flutter.baseUrl", DEFAULT_SERVER);
        if (token == null || token.isEmpty() || user == null || server == null) return null;
        if (!server.startsWith("https://") && !server.startsWith("http://")) return null;
        try {
            long id = new JSONObject(user).getLong("id");
            return new Session(server, token, id);
        } catch (JSONException e) {
            return null;
        }
    }

    private static JSONObject fetch(Session session) throws IOException, JSONException {
        URL url = new URL(session.server + "/notifications");
        HttpURLConnection request = (HttpURLConnection) url.openConnection();
        try {
            request.setConnectTimeout(5000);
            request.setReadTimeout(10000);
            request.setInstanceFollowRedirects(false);
            request.setRequestProperty("Authorization", "Bearer " + session.token);
            request.setRequestProperty("Accept", "application/json");
            if (request.getResponseCode() != HttpURLConnection.HTTP_OK) return null;
            try (InputStream input = request.getInputStream();
                 ByteArrayOutputStream data = new ByteArrayOutputStream()) {
                byte[] chunk = new byte[4096];
                for (int read; (read = input.read(chunk)) != -1;) {
                    if (data.size() + read > MAX_RESPONSE_BYTES) return null;
                    data.write(chunk, 0, read);
                }
                return new JSONObject(new String(data.toByteArray(), StandardCharsets.UTF_8));
            }
        } finally {
            request.disconnect();
        }
    }

    private void postUnread(Session session, JSONObject response) {
        JSONArray notices = response.optJSONArray("notifications");
        if (notices == null) return;
        SharedPreferences prefs = getSharedPreferences(PREFS, MODE_PRIVATE);
        String key = "last_notice:" + session.userId + ":" + session.server;
        long seen = prefs.getLong(key, 0);
        long newest = seen;
        JSONObject latestUnread = null;
        int newUnread = 0;
        for (int i = 0; i < notices.length(); i++) {
            JSONObject notice = notices.optJSONObject(i);
            if (notice == null) continue;
            long id = notice.optLong("id");
            newest = Math.max(newest, id);
            if (id <= seen || notice.optInt("is_read", -1) != 0) continue;
            newUnread++;
            if (latestUnread == null || id > latestUnread.optLong("id")) latestUnread = notice;
        }
        if (latestUnread != null) showNotice(latestUnread, newUnread);
        if (newest > seen) prefs.edit().putLong(key, newest).apply();
    }

    private void showNotice(JSONObject notice, int unread) {
        NotificationManager manager = getSystemService(NotificationManager.class);
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(new NotificationChannel(
                    CHANNEL_ID, "工单消息", NotificationManager.IMPORTANCE_DEFAULT));
        }
        Intent open = new Intent(this, MainActivity.class)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        PendingIntent launch = PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_IMMUTABLE);
        String title = unread == 1 ? notice.optString("title", "工单消息") : unread + " 条新工单消息";
        String body = notice.optString("body", "打开校园报修查看消息");
        Notification.Builder builder = Build.VERSION.SDK_INT >= 26
                ? new Notification.Builder(this, CHANNEL_ID) : new Notification.Builder(this);
        manager.notify(NOTICE_ID, builder.setSmallIcon(R.drawable.ic_work_order_notice)
                .setContentTitle(title).setContentText(body).setAutoCancel(true)
                .setStyle(new Notification.BigTextStyle().bigText(body))
                .setVisibility(Notification.VISIBILITY_PRIVATE).setContentIntent(launch).build());
    }

    private static final class Session {
        final String server;
        final String token;
        final long userId;

        Session(String server, String token, long userId) {
            this.server = server;
            this.token = token;
            this.userId = userId;
        }

        boolean matches(Session other) {
            return other != null && userId == other.userId
                    && server.equals(other.server) && token.equals(other.token);
        }
    }
}
