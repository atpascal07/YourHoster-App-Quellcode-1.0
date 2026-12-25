import Foundation
import Capacitor
import WidgetKit

/// Hands the app's sign-in to the home screen widget through the shared App Group and redraws it.
@objc(WidgetBridgePlugin)
public class WidgetBridgePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "WidgetBridgePlugin"
    public let jsName = "WidgetBridge"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "save", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "clear", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "refresh", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "info", returnType: CAPPluginReturnPromise),
    ]

    static let group = "group.at.yourhoster.app"
    private var shared: UserDefaults? { UserDefaults(suiteName: Self.group) }

    @objc func save(_ call: CAPPluginCall) {
        guard let token = call.getString("token"), !token.isEmpty else { return call.reject("token missing") }
        guard let d = shared else { return call.reject("App Group missing") }
        d.set(token, forKey: "token")
        d.set(call.getString("api") ?? "https://yourhoster.at/api/v1/app", forKey: "api")
        reload()
        call.resolve()
    }

    @objc func clear(_ call: CAPPluginCall) {
        shared?.removeObject(forKey: "token")
        reload()
        call.resolve()
    }

    @objc func refresh(_ call: CAPPluginCall) {
        reload()
        call.resolve()
    }

    @objc func info(_ call: CAPPluginCall) {
        call.resolve(["group": shared != nil])
    }

    private func reload() {
        if #available(iOS 14.0, *) { WidgetCenter.shared.reloadAllTimelines() }
    }
}
