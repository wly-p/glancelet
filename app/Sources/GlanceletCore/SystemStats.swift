import Darwin
import Foundation
import IOKit

public enum Metric: String, CaseIterable, Sendable {
    case cpu, gpu, ram
    public var label: String { rawValue.uppercased() }
}

public struct SystemStats: Sendable {
    /// Up to 64 values from 0 to 1, one per second, oldest first. Empty if never readable.
    public var history: [Metric: [Double]] = [:]
    public var sampled = Date.distantPast
    public init() {}

    public subscript(metric: Metric) -> Double? { history[metric]?.last }

    /// The latest value, eased in over the first half second so that levels glide.
    func eased(_ metric: Metric, at now: Date) -> Double? {
        guard let values = history[metric], let last = values.last else { return nil }
        let f = min(1, max(0, now.timeIntervalSince(sampled) * 2)), before = values.dropLast().last ?? last
        return before + (last - before) * f * f * (3 - 2 * f)
    }
}

/// Samples CPU, GPU and memory use. Call once a second.
public final class SystemSampler {
    private var last: (busy: UInt64, total: UInt64)?
    public private(set) var stats = SystemStats()

    public init() {}

    public func sample(at now: Date = Date()) {
        record(.cpu, cpu())
        record(.gpu, gpu())
        record(.ram, memory())
        stats.sampled = now
    }

    private func record(_ metric: Metric, _ value: Double?) {
        // A value that stops being readable disappears instead of freezing.
        stats.history[metric] = value.map { ((stats.history[metric] ?? []) + [min(1, max(0, $0))]).suffix(64) }
    }

    private func cpu() -> Double? {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard ok == KERN_SUCCESS else { return nil }
        let t = load.cpu_ticks
        let busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3), total = busy + UInt64(t.2)
        defer { last = (busy, total) }
        guard let last, total > last.total, busy >= last.busy else { return stats[.cpu] }
        return Double(busy - last.busy) / Double(total - last.total)
    }

    /// The driver's own utilization figure. Apple does not document it, so it may be missing.
    private func gpu() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var highest: Double?
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let values = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, nil, 0)?.takeRetainedValue() as? [String: Any]
            if let percent = values?["Device Utilization %"] as? Double { highest = max(highest ?? 0, percent / 100) }
        }
        return highest
    }

    private func memory() -> Double? {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        guard ok == KERN_SUCCESS else { return nil }
        let anonymous = UInt64(vm.internal_page_count) - min(UInt64(vm.internal_page_count), UInt64(vm.purgeable_count))
        let used = (anonymous + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * UInt64(getpagesize())
        return Double(used) / Double(ProcessInfo.processInfo.physicalMemory)
    }
}
