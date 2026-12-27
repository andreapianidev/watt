import Foundation
import WattKit

/// Potenza nel tempo, per il grafico della finestra e per media e picco.
struct PowerHistory {

    struct Point: Identifiable {
        var id: Int
        var at: Date
        var cpuWatts: Double
        var gpuWatts: Double
        var totalWatts: Double
    }

    private(set) var points: [Point] = []
    /// Picco da quando l'app e' aperta, non della sola finestra visibile.
    private(set) var peakWatts: Double?
    private var nextID = 0
    /// Cinque minuti, a un campione ogni due secondi.
    let capacity = 150

    mutating func append(_ sample: PowerSample, at date: Date = Date()) {
        guard let total = sample.packageMilliwatts else { return }
        // Dopo una pausa (finestra chiusa) la curva unirebbe due momenti
        // lontani con una retta che non e' mai esistita.
        if let last = points.last, date.timeIntervalSince(last.at) > 30 {
            points.removeAll()
        }
        points.append(Point(id: nextID, at: date,
                            cpuWatts: (sample.cpuMilliwatts ?? 0) / 1000,
                            gpuWatts: (sample.gpuMilliwatts ?? 0) / 1000,
                            totalWatts: total / 1000))
        nextID += 1
        peakWatts = max(peakWatts ?? 0, total / 1000)
        if points.count > capacity { points.removeFirst(points.count - capacity) }
    }

    var averageWatts: Double? {
        guard !points.isEmpty else { return nil }
        return points.map(\.totalWatts).reduce(0, +) / Double(points.count)
    }
}
