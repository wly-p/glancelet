import Darwin
import Foundation

public struct SystemStats: Sendable {
    public var cpu = 0.0          // 0...1
    public var memory = 0.0       // 0...1
    public var history: [Double] = []   // cpu, oldest first
    public init() {}
}

/// Samples CPU and memory use. Call about once a second.
public final class SystemSampler {
    private var last: (busy: UInt64, total: UInt64)?
    public private(set) var stats = SystemStats()

    public init() {}

    public func sample() {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        if ok == KERN_SUCCESS {
            let t = load.cpu_ticks
            let busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3), total = busy + UInt64(t.2)
            if let last, total > last.total, busy >= last.busy {
                stats.cpu = Double(busy - last.busy) / Double(total - last.total)
                stats.history = Array((stats.history + [stats.cpu]).suffix(64))
            }
            last = (busy, total)
        }
        var vm = vm_statistics64()
        count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let vmOK = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        if vmOK == KERN_SUCCESS {
            let anonymous = UInt64(vm.internal_page_count) - min(UInt64(vm.internal_page_count), UInt64(vm.purgeable_count))
            let used = (anonymous + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * UInt64(getpagesize())
            stats.memory = min(1, Double(used) / Double(ProcessInfo.processInfo.physicalMemory))
        }
    }
}
