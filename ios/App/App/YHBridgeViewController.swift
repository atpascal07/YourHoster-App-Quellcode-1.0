import UIKit
import Capacitor

/// The app's web view controller. Registers the app's own plugins (home screen widget bridge).
class YHBridgeViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(WidgetBridgePlugin())
    }
}
