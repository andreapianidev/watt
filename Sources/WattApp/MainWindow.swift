import AppKit
import SwiftUI
import WattKit

/// La finestra con tutte le letture. L'icona nel Dock esiste solo finche'
/// la finestra e' aperta: chiusa, Watt torna a vivere nella barra dei menu.
@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {

    private let controller: PowerController
    private let model: MonitorModel
    private let onVisibility: (Bool) -> Void
    private var window: NSWindow?

    init(controller: PowerController, helper: HelperConnection,
         onVisibility: @escaping (Bool) -> Void) {
        self.controller = controller
        self.model = MonitorModel(openApproval: { helper.openLoginItemsSettings() })
        self.onVisibility = onVisibility
        super.init()
        controller.onWindowChange = { [weak self] in self?.refresh() }
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.setActivationPolicy(.regular)
        model.opened()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        onVisibility(true)
    }

    private func makeWindow() -> NSWindow {
        // Alta quanto basta per vedere tutto senza scorrere, se lo schermo c'e'.
        let height = min(930, (NSScreen.main?.visibleFrame.height ?? 800) - 40)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: height),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.title = "Watt"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 640, height: 460)
        window.contentView = NSHostingView(rootView: MonitorView(model: model))
        window.center()
        window.setFrameAutosaveName("WattMonitor")
        window.delegate = self
        return window
    }

    private var isOnScreen: Bool {
        window?.isVisible == true && window?.occlusionState.contains(.visible) == true
    }

    private func refresh() {
        guard isOnScreen else { return }
        model.update(from: controller)
    }

    func windowWillClose(_ notification: Notification) {
        onVisibility(false)
        NSApp.setActivationPolicy(.accessory)
    }

    /// Finestra coperta o ridotta nel Dock: nessuno guarda, e un powermetrics
    /// ogni due secondi sarebbe sprecato.
    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard window?.isVisible == true else { return }
        onVisibility(isOnScreen)
        refresh()
    }
}

/// Copia delle letture per SwiftUI, aggiornata in un colpo solo a ogni giro.
@MainActor
final class MonitorModel: ObservableObject {

    struct Readings {
        var sample: PowerSample?
        var memory: MemoryReader.Snapshot?
        var temperatures: ThermalSensors.Summary?
        var battery: BatterySnapshot?
        var power = PowerHistory()
        var heat = TemperatureHistory()
        var processes: [ProcessSnapshot.Entry] = []
        var finding: Diagnosis.Finding?
    }

    @Published private(set) var readings = Readings()
    let openApproval: () -> Void
    private var openedAt = Date()

    init(openApproval: @escaping () -> Void) { self.openApproval = openApproval }

    func opened() { openedAt = Date() }

    /// I watt arrivano solo dall'helper: se dopo qualche secondo mancano
    /// ancora, l'helper non risponde e va detto, non lasciato indovinare.
    var helperMissing: Bool {
        readings.sample?.packageMilliwatts == nil
            && Date().timeIntervalSince(openedAt) > 8
    }

    func update(from controller: PowerController) {
        readings = Readings(
            sample: controller.lastSample, memory: controller.memory,
            temperatures: controller.temperatures,
            battery: controller.batterySnapshot,
            power: controller.powerHistory, heat: controller.history,
            processes: controller.processes, finding: controller.findings.first)
    }

    static let chipName: String = {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        guard size > 0 else { return "Apple Silicon" }
        var bytes = [UInt8](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &bytes, &size, nil, 0)
        return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }()
}
