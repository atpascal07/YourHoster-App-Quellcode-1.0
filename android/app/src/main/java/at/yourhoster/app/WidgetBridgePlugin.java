package at.yourhoster.app;

import android.content.Context;
import android.content.SharedPreferences;

import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

/**
 * Gives the home screen widget the app's sign-in (API address + token) and asks it to redraw.
 * The token is stored in the app's private storage only, like the app itself does.
 */
@CapacitorPlugin(name = "WidgetBridge")
public class WidgetBridgePlugin extends Plugin {

    static final String PREFS = "yh_widget";

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    @PluginMethod
    public void save(PluginCall call) {
        String token = call.getString("token");
        String api = call.getString("api", "https://yourhoster.at/api/v1/app");
        if (token == null || token.isEmpty()) {
            call.reject("token missing");
            return;
        }
        prefs(getContext()).edit().putString("token", token).putString("api", api).apply();
        ServerWidget.updateAll(getContext());
        call.resolve();
    }

    @PluginMethod
    public void clear(PluginCall call) {
        prefs(getContext()).edit().clear().apply();
        ServerWidget.updateAll(getContext());
        call.resolve();
    }

    @PluginMethod
    public void refresh(PluginCall call) {
        ServerWidget.updateAll(getContext());
        call.resolve();
    }

    @PluginMethod
    public void info(PluginCall call) {
        JSObject r = new JSObject();
        r.put("widgets", ServerWidget.count(getContext()));
        r.put("fcm", BuildConfig.YH_FCM);
        call.resolve(r);
    }
}
