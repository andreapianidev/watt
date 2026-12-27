import Darwin
import Foundation

/// Uso di ogni core dai contatori del kernel: niente root, risposta immediata.
///
/// `powermetrics` e' piu' ricco ma passa dall'helper, che puo' essere
/// occupato o assente. Con questa lettura i core si vedono comunque.
public final class CoreLoadReader {

    private var previous: [(busy: UInt32, total: UInt32)] = []
    private let efficiencyCount: Int

    public init() {
        var count: Int32 = 0
        var size = MemoryLayout<Int32>.size
        sysctlbyname("hw.perflevel1.logicalcpu", &count, &size, nil, 0)
        efficiencyCount = Int(count)
        _ = read(pCoreMHz: nil, eCoreMHz: nil)
    }

    /// I core efficienti vengono per primi nella numerazione di macOS, la
    /// stessa di `powermetrics`. La frequenza e' quella del gruppo.
    public func read(pCoreMHz: Double?, eCoreMHz: Double?) -> [PowerSample.Core]? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO,
                                  &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        }

        let states = Int(CPU_STATE_MAX)
        let current = (0..<Int(cpuCount)).map { cpu -> (busy: UInt32, total: UInt32) in
            let ticks = (0..<states).map { UInt32(bitPattern: info[cpu * states + $0]) }
            let total = ticks.reduce(0, &+)
            return (total &- ticks[Int(CPU_STATE_IDLE)], total)
        }
        defer { previous = current }
        guard previous.count == current.count else { return nil }

        return current.indices.map { cpu in
            let total = current[cpu].total &- previous[cpu].total
            let busy = current[cpu].busy &- previous[cpu].busy
            let isPerformance = cpu >= efficiencyCount
            return PowerSample.Core(
                id: cpu, isPerformance: isPerformance,
                mhz: (isPerformance ? pCoreMHz : eCoreMHz) ?? 0,
                active: total == 0 ? 0 : min(1, Double(busy) / Double(total)))
        }
    }
}
