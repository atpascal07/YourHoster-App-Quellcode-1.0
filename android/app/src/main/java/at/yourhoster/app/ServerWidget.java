package at.yourhoster.app;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Bundle;
import android.view.View;
import android.widget.RemoteViews;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.text.DateFormat;
import java.util.Date;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Home screen widget: status of the customer's servers, unread messages and the next payment. */
public class ServerWidget extends AppWidgetProvider {

    static final String ACTION_REFRESH = "at.yourhoster.app.WIDGET_REFRESH";
    private static final ExecutorService POOL = Executors.newSingleThreadExecutor();
    private static final int[] ROWS = {R.id.row1, R.id.row2, R.id.row3, R.id.row4};
    private static final int[] DOTS = {R.id.dot1, R.id.dot2, R.id.dot3, R.id.dot4};
    private static final int[] NAMES = {R.id.name1, R.id.name2, R.id.name3, R.id.name4};
    private static final int[] STATES = {R.id.state1, R.id.state2, R.id.state3, R.id.state4};

    public static void updateAll(Context ctx) {
        Intent i = new Intent(ctx, ServerWidget.class).setAction(ACTION_REFRESH);
        ctx.sendBroadcast(i);
    }

    public static int count(Context ctx) {
        return AppWidgetManager.getInstance(ctx).getAppWidgetIds(new ComponentName(ctx, ServerWidget.class)).length;
    }

    @Override
    public void onUpdate(Context ctx, AppWidgetManager mgr, int[] ids) {
        refresh(ctx, mgr, ids, goAsync());
    }

    @Override
    public void onAppWidgetOptionsChanged(Context ctx, AppWidgetManager mgr, int id, Bundle newOptions) {
        refresh(ctx, mgr, new int[]{id}, goAsync());
    }

    @Override
    public void onReceive(Context ctx, Intent intent) {
        if (ACTION_REFRESH.equals(intent.getAction())) {
            AppWidgetManager mgr = AppWidgetManager.getInstance(ctx);
            int[] ids = mgr.getAppWidgetIds(new ComponentName(ctx, ServerWidget.class));
            if (ids.length > 0) {
                for (int id : ids) mgr.updateAppWidget(id, loadingViews(ctx));
                refresh(ctx, mgr, ids, goAsync());
            }
            return;
        }
        super.onReceive(ctx, intent);
    }

    private void refresh(Context ctx, AppWidgetManager mgr, int[] ids, PendingResult pending) {
        final Context app = ctx.getApplicationContext();
        POOL.execute(() -> {
            try {
                SharedPreferences p = WidgetBridgePlugin.prefs(app);
                String token = p.getString("token", null);
                String api = p.getString("api", "https://yourhoster.at/api/v1/app");
                RemoteViews views;
                if (token == null) {
                    views = messageViews(app, app.getString(R.string.widget_signed_out));
                } else {
                    JSONObject d = fetch(api + "/widget", token);
                    if (d == null) {
                        views = messageViews(app, app.getString(R.string.widget_offline));
                    } else if (d.optBoolean("_unauthorized")) {
                        p.edit().remove("token").apply();
                        views = messageViews(app, app.getString(R.string.widget_signed_out));
                    } else {
                        views = dataViews(app, d);
                    }
                }
                for (int id : ids) mgr.updateAppWidget(id, views);
            } catch (Exception e) {
                for (int id : ids) mgr.updateAppWidget(id, messageViews(app, app.getString(R.string.widget_offline)));
            } finally {
                pending.finish();
            }
        });
    }

    private static JSONObject fetch(String url, String token) {
        HttpURLConnection c = null;
        try {
            c = (HttpURLConnection) new URL(url).openConnection();
            c.setConnectTimeout(6000);
            c.setReadTimeout(6000);
            c.setRequestProperty("Accept", "application/json");
            c.setRequestProperty("Authorization", "Bearer " + token);
            c.setRequestProperty("User-Agent", "YourHosterWidget/1.0 Android");
            int code = c.getResponseCode();
            if (code == 401) return new JSONObject().put("_unauthorized", true);
            if (code != 200) return null;
            StringBuilder sb = new StringBuilder();
            try (BufferedReader r = new BufferedReader(new InputStreamReader(c.getInputStream(), StandardCharsets.UTF_8))) {
                String line;
                while ((line = r.readLine()) != null) sb.append(line);
            }
            return new JSONObject(sb.toString());
        } catch (Exception e) {
            return null;
        } finally {
            if (c != null) c.disconnect();
        }
    }

    private static PendingIntent openApp(Context ctx, String path, int request) {
        Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse("yourhoster://open" + (path == null ? "/" : path)), ctx, MainActivity.class);
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        return PendingIntent.getActivity(ctx, request, i, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    private static PendingIntent refreshIntent(Context ctx) {
        Intent i = new Intent(ctx, ServerWidget.class).setAction(ACTION_REFRESH);
        return PendingIntent.getBroadcast(ctx, 1, i, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    private static RemoteViews base(Context ctx) {
        RemoteViews v = new RemoteViews(ctx.getPackageName(), R.layout.widget_servers);
        v.setOnClickPendingIntent(R.id.widget_root, openApp(ctx, "/dashboard", 10));
        v.setOnClickPendingIntent(R.id.refresh, refreshIntent(ctx));
        v.setViewVisibility(R.id.progress, View.GONE);
        v.setViewVisibility(R.id.refresh, View.VISIBLE);
        return v;
    }

    private static RemoteViews loadingViews(Context ctx) {
        RemoteViews v = new RemoteViews(ctx.getPackageName(), R.layout.widget_servers);
        v.setViewVisibility(R.id.refresh, View.GONE);
        v.setViewVisibility(R.id.progress, View.VISIBLE);
        return v;
    }

    private static RemoteViews messageViews(Context ctx, String text) {
        RemoteViews v = base(ctx);
        for (int r : ROWS) v.setViewVisibility(r, View.GONE);
        v.setViewVisibility(R.id.badge, View.GONE);
        v.setViewVisibility(R.id.footer, View.GONE);
        v.setViewVisibility(R.id.message, View.VISIBLE);
        v.setTextViewText(R.id.message, text);
        return v;
    }

    private static RemoteViews dataViews(Context ctx, JSONObject d) {
        RemoteViews v = base(ctx);
        JSONArray servers = d.optJSONArray("servers");
        int n = servers == null ? 0 : servers.length();
        int online = 0;
        for (int i = 0; i < ROWS.length; i++) {
            if (i < n) {
                JSONObject s = servers.optJSONObject(i);
                String state = s.optString("state", "unknown");
                if ("running".equals(state) || "cloud".equals(state)) online++;
                v.setViewVisibility(ROWS[i], View.VISIBLE);
                v.setTextViewText(NAMES[i], s.optString("name"));
                v.setTextViewText(STATES[i], stateText(ctx, s));
                v.setImageViewResource(DOTS[i], dot(state));
                v.setOnClickPendingIntent(ROWS[i], openApp(ctx, "/servers/" + s.optString("id"), 20 + i));
            } else {
                v.setViewVisibility(ROWS[i], View.GONE);
            }
        }
        for (int i = ROWS.length; i < n; i++) {
            String st = servers.optJSONObject(i).optString("state");
            if ("running".equals(st) || "cloud".equals(st)) online++;
        }
        if (n == 0) {
            v.setViewVisibility(R.id.message, View.VISIBLE);
            v.setTextViewText(R.id.message, ctx.getString(R.string.widget_no_servers));
        } else {
            v.setViewVisibility(R.id.message, View.GONE);
        }
        v.setTextViewText(R.id.subtitle, n == 0 ? ctx.getString(R.string.app_name) : ctx.getString(R.string.widget_online, online, n));
        int unread = d.optInt("unread", 0);
        v.setViewVisibility(R.id.badge, unread > 0 ? View.VISIBLE : View.GONE);
        v.setTextViewText(R.id.badge, unread > 99 ? "99+" : String.valueOf(unread));
        JSONObject pay = d.optJSONObject("next_payment");
        String time = DateFormat.getTimeInstance(DateFormat.SHORT).format(new Date());
        if (pay != null) {
            v.setTextViewText(R.id.footer, ctx.getString(R.string.widget_next_payment, pay.optString("label"), pay.optString("amount"), time));
        } else {
            v.setTextViewText(R.id.footer, ctx.getString(R.string.widget_updated, time));
        }
        v.setViewVisibility(R.id.footer, View.VISIBLE);
        return v;
    }

    private static int dot(String state) {
        switch (state) {
            case "running":
            case "cloud":
                return R.drawable.widget_dot_on;
            case "starting":
            case "stopping":
            case "installing":
                return R.drawable.widget_dot_warn;
            case "offline":
            case "suspended":
                return R.drawable.widget_dot_off;
            default:
                return R.drawable.widget_dot_idle;
        }
    }

    private static String stateText(Context ctx, JSONObject s) {
        String state = s.optString("state", "unknown");
        if ("running".equals(state) && !s.isNull("players")) {
            int p = s.optInt("players");
            return s.isNull("max") ? ctx.getString(R.string.widget_players, p) : ctx.getString(R.string.widget_players_max, p, s.optInt("max"));
        }
        switch (state) {
            case "running": return ctx.getString(R.string.widget_state_running);
            case "cloud": return ctx.getString(R.string.widget_state_cloud);
            case "starting": return ctx.getString(R.string.widget_state_starting);
            case "stopping": return ctx.getString(R.string.widget_state_stopping);
            case "installing": return ctx.getString(R.string.widget_state_installing);
            case "offline": return ctx.getString(R.string.widget_state_offline);
            case "suspended": return ctx.getString(R.string.widget_state_suspended);
            default: return "…";
        }
    }
}
