import Charts
import SwiftUI
import WattKit

struct MonitorView: View {

    @ObservedObject var model: MonitorModel

    private var readings: MonitorModel.Readings { model.readings }
    private var sample: PowerSample? { readings.sample }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                throttlePanel
                if readings.helperUnreachable { helperNotice }
                if let finding = readings.finding, finding.severity >= .warning {
                    FindingRow(finding: finding)
                }
                HStack(alignment: .top, spacing: 12) {
                    cpuPanel
                    VStack(spacing: 12) {
                        gpuPanel
                        memoryPanel
                    }
                }
                powerPanel
                HStack(alignment: .top, spacing: 12) {
                    heatPanel
                    processPanel
                }
            }
            .padding(16)
        }
        .frame(minWidth: 640, minHeight: 460)
        .monospacedDigit()
    }

    // MARK: - Testata

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(MonitorModel.chipName).font(.title2.weight(.semibold))
                Text(coreSummary).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if let celsius = readings.temperatures?.socCelsius {
                Text(ThermalSensors.Summary.format(celsius))
                    .font(.title2.weight(.medium))
            }
        }
    }

    private var coreSummary: String {
        guard let cores = sample?.cores else { return L("Reading…") }
        let fast = cores.filter(\.isPerformance).count
        return L("%d performance cores, %d efficiency cores", fast, cores.count - fast)
    }

    private var helperNotice: some View {
        HStack {
            Label(L("Power, GPU and processes need the helper, which is not responding."),
                  systemImage: "exclamationmark.triangle.fill")
            Spacer()
            Button(L("Open System Settings"), action: model.openApproval)
        }
        .padding(12)
        .background(.orange.opacity(0.15), in: .rect(cornerRadius: 10))
    }

    // MARK: - Pannelli

    /// Throttle si' o no: e' la domanda per cui si apre Watt, sta in cima.
    private var throttlePanel: some View {
        let log = readings.throttle
        let pressure = sample?.thermalPressure ?? .unknown
        let known = sample?.thermalPressureMeasured == true
        let color: Color = !known ? .secondary
            : pressure.demandsAttention ? .red : log.isLimited ? .orange : .green
        return HStack(spacing: 14) {
            Image(systemName: known ? pressure.symbolName : "questionmark.circle")
                .font(.title).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(!known ? L("Throttle: unknown")
                     : log.isLimited ? L("Throttle: YES") : L("Throttle: NO"))
                    .font(.title3.weight(.bold)).foregroundStyle(color)
                Text(!known ? L("Reading…")
                     : log.isLimited ? L("The Mac is slowing down because of heat")
                                     : L("No heat limit right now"))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            fact(L("Heat level"), pressure.label)
            fact(L("Speed now"), sample?.pCoreCeilingFraction
                .map { String(format: "%.0f%%", $0 * 100) } ?? "n/d")
                .help(L("Clock of the performance cores while they work, against their maximum. "
                      + "When throttle is NO, a low value only means there is little to do."))
            fact(log.isLimited ? L("Limited for") : L("Free for"),
                 log.since.map { duration(Date().timeIntervalSince($0)) } ?? "n/d")
            fact(L("Limited in total"), duration(log.limitedSeconds())
                 + (log.limitedShare().map { String(format: " (%.0f%%)", $0 * 100) } ?? ""))
                .help(L("Since Watt was opened: %d times", log.episodes))
        }
        .padding(14)
        .background(color.opacity(0.12), in: .rect(cornerRadius: 12))
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.weight(.semibold))
        }
        .lineLimit(1)
        .fixedSize()
    }

    private func duration(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds))
        if total < 60 { return "\(total) s" }
        if total < 3600 { return "\(total / 60) min" }
        return "\(total / 3600) h \(total % 3600 / 60) min"
    }

    private var cpuPanel: some View {
        Panel(title: "CPU", value: watts(sample?.cpuMilliwatts)) {
            Meter(label: L("Performance"),
                  detail: clock(sample?.pCoreMHz, ceiling: sample?.pCoreCeilingMHz),
                  fraction: sample?.averageActive(performance: true), tint: .blue)
            Meter(label: L("Efficiency"),
                  detail: clock(sample?.eCoreMHz, ceiling: sample?.eCoreCeilingMHz),
                  fraction: sample?.averageActive(performance: false), tint: .teal)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(sample?.cores ?? []) { CoreColumn(core: $0) }
            }
            .frame(height: 104)
            .padding(.top, 4)
        }
    }

    private var gpuPanel: some View {
        Panel(title: "GPU", value: watts(sample?.gpuMilliwatts)) {
            Meter(label: L("Usage"),
                  detail: clock(sample?.gpuMHz, ceiling: sample?.gpuCeilingMHz),
                  fraction: sample?.gpuActive, tint: .purple)
            Row("Neural Engine", value: watts(sample?.aneMilliwatts))
                .font(.callout)
        }
    }

    private var memoryPanel: some View {
        let memory = readings.memory
        let total = Double(memory?.totalBytes ?? 1)
        let used = memory.map { total - Double(min($0.availableBytes, $0.totalBytes)) }
        return Panel(title: L("Memory"),
                     value: used.map { gigabytes($0) + " / " + gigabytes(total) } ?? "n/d") {
            Meter(label: L("In use"), detail: "", fraction: used.map { $0 / total },
                  tint: .green)
            Row(L("Compressed"),
                           value: memory.map { gigabytes(Double($0.compressedBytes)) } ?? "n/d")
                .font(.callout)
            Row("Swap", value: memory.map {
                gigabytes(Double($0.swapUsedBytes)) + " / "
                    + gigabytes(Double($0.swapTotalBytes))
            } ?? "n/d")
            .font(.callout)
        }
    }

    private var powerPanel: some View {
        let history = readings.power
        return Panel(title: L("Power draw"), value: watts(sample?.packageMilliwatts)) {
            HStack(spacing: 16) {
                caption(L("Average"), history.averageWatts)
                caption(L("Peak"), history.peakWatts)
                if let wall = readings.battery?.systemWatts {
                    caption(L("Whole Mac"), wall)
                }
                Spacer()
            }
            Chart(history.points) { point in
                AreaMark(x: .value("t", point.at), y: .value("W", point.totalWatts))
                    .foregroundStyle(.orange.opacity(0.15))
                LineMark(x: .value("t", point.at), y: .value("W", point.totalWatts),
                         series: .value("s", "total"))
                    .foregroundStyle(by: .value("s", L("Total")))
                LineMark(x: .value("t", point.at), y: .value("W", point.cpuWatts),
                         series: .value("s", "cpu"))
                    .foregroundStyle(by: .value("s", "CPU"))
                LineMark(x: .value("t", point.at), y: .value("W", point.gpuWatts),
                         series: .value("s", "gpu"))
                    .foregroundStyle(by: .value("s", "GPU"))
            }
            .chartForegroundStyleScale([L("Total"): Color.orange, "CPU": .blue, "GPU": .purple])
            .chartYAxisLabel("W")
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
            .frame(height: 130)
        }
    }

    private var heatPanel: some View {
        Panel(title: L("Temperature"),
              value: ThermalSensors.Summary.format(readings.temperatures?.socCelsius)) {
            let range = readings.heat.range
            Chart(Array(readings.heat.points.enumerated()), id: \.offset) { _, point in
                LineMark(x: .value("t", point.at), y: .value("°C", point.maximum))
                    .foregroundStyle(.red)
            }
            .chartYScale(domain: range.low...range.high)
            .chartYAxisLabel("°C")
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
            .frame(height: 110)
            Row(L("Battery"), value: batteryText).font(.callout)
            Row("SSD", value: ThermalSensors.Summary
                .format(readings.temperatures?.storageCelsius)).font(.callout)
        }
    }

    private var batteryText: String {
        let heat = ThermalSensors.Summary.format(readings.temperatures?.batteryCelsius)
        guard let charge = readings.battery?.chargePercent else { return heat }
        return "\(charge)%, \(heat)"
    }

    private var processPanel: some View {
        Panel(title: L("Processes"), value: "") {
            let busiest = readings.processes
                .sorted { $0.cpuPercent > $1.cpuPercent }.prefix(8)
            if busiest.isEmpty {
                Text(L("Reading…")).font(.callout).foregroundStyle(.secondary)
            }
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 5) {
                ForEach(Array(busiest), id: \.pid) { entry in
                    GridRow {
                        Text(entry.name).lineLimit(1).truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(String(format: "%.0f%%", entry.cpuPercent))
                        Text(gigabytes(entry.memoryMB * 1_048_576))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .font(.callout)
        }
    }

    // MARK: - Testi

    private func caption(_ label: String, _ value: Double?) -> some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(.secondary)
            Text(value.map { String(format: "%.1f W", $0) } ?? "n/d")
        }
        .font(.callout)
    }

    private func watts(_ milliwatts: Double?) -> String {
        milliwatts.map { String(format: "%.2f W", $0 / 1000) } ?? "n/d"
    }

    private func gigabytes(_ bytes: Double) -> String {
        String(format: "%.1f GB", bytes / 1_073_741_824)
    }

    private func clock(_ mhz: Double?, ceiling: Double?) -> String {
        guard let mhz else { return "n/d" }
        guard let ceiling, ceiling > 0 else { return String(format: "%.2f GHz", mhz / 1000) }
        return L("%.2f of %.2f GHz", mhz / 1000, ceiling / 1000)
    }
}

// MARK: - Pezzi

private struct Panel<Content: View>: View {
    let title: String
    let value: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Text(value).font(.title3.weight(.semibold))
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(.background.secondary, in: .rect(cornerRadius: 12))
    }
}

private struct Row: View {
    let label: String
    let value: String

    init(_ label: String, value: String) {
        self.label = label
        self.value = value
    }

    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value)
        }
    }
}

private struct Meter: View {
    let label: String
    let detail: String
    let fraction: Double?
    let tint: Color

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(label)
                Text(detail).foregroundStyle(.secondary)
                Spacer()
                Text(fraction.map { String(format: "%.0f%%", $0 * 100) } ?? "n/d")
            }
            .font(.callout)
            ProgressView(value: min(1, max(0, fraction ?? 0))).tint(tint)
        }
    }
}

private struct CoreColumn: View {
    let core: PowerSample.Core

    var body: some View {
        VStack(spacing: 3) {
            Text(String(format: "%.0f", core.active * 100))
            GeometryReader { proxy in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 4).fill(.quaternary)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(core.isPerformance ? Color.blue : .teal)
                        .frame(height: proxy.size.height * core.active)
                }
            }
            Text((core.isPerformance ? "P" : "E") + "\(core.id + 1)")
                .foregroundStyle(.secondary)
        }
        .font(.caption)
        .help(String(format: "%.0f MHz", core.mhz))
    }
}

private struct FindingRow: View {
    let finding: Diagnosis.Finding

    var body: some View {
        let color: Color = finding.severity == .critical ? .red : .orange
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: finding.severity.symbolName).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(finding.title).font(.callout.weight(.semibold))
                Text(finding.measured).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(color.opacity(0.1), in: .rect(cornerRadius: 10))
        .help(finding.advice)
    }
}
