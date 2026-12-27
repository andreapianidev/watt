import AppKit
import WattKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var helper: HelperConnection!
    private var controller: PowerController!
    private var menuBar: MenuBarController!
    private var mainWindow: MainWindowController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        helper = HelperConnection()
        controller = PowerController(helper: helper)

        switch helper.install() {
        case .installed:
            break
        case .needsApproval:
            // Non si apre subito Impostazioni di Sistema: un'app che al primo
            // avvio dirotta l'utente altrove e' invadente. Lo si segnala al
            // primo cambio di profilo, quando l'approvazione serve davvero.
            NSLog("[Watt] helper in attesa di approvazione")
        case .failed(let message):
            NSLog("[Watt] registrazione helper fallita: %@", message)
        }

        menuBar = MenuBarController(controller: controller, helper: helper)
        mainWindow = MainWindowController(controller: controller, helper: helper) {
            [weak self] in self?.menuBar.setWindowVisible($0)
        }
        menuBar.onOpenWindow = { [weak self] in self?.mainWindow.show() }
        NSApp.mainMenu = Self.makeMainMenu()
        controller.reapplyAtLaunch()

        // All'accensione del Mac resta in barra; aperta con un clic, si vede.
        if !openedAtLogin { mainWindow.show() }
    }

    private var openedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
            == keyAELaunchedAsLogInItem
    }

    /// Secondo clic sull'app gia' aperta.
    func applicationShouldHandleReopen(_ sender: NSApplication,
                                       hasVisibleWindows: Bool) -> Bool {
        mainWindow.show()
        return false
    }

    private static func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        let app = NSMenu()
        app.addItem(withTitle: L("Quit Watt"),
                    action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let window = NSMenu(title: L("Window"))
        window.addItem(withTitle: L("Close"),
                       action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: L("Minimize"),
                       action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        for submenu in [app, window] {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }
        return main
    }

    /// L'assertion di sospensione e' legata al processo, ma App Nap no:
    /// va rimessa a posto esplicitamente, altrimenti resterebbe disattivato
    /// per l'intero sistema dopo la chiusura di Watt.
    func applicationWillTerminate(_ notification: Notification) {
        AppNapControl.setDisabled(false)
    }
}
