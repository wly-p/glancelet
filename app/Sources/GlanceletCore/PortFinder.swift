import Foundation
import IOKit
import IOKit.serial

public enum PortFinder {
    /// FTDI, CH340, CP210x, Arduino: the USB serial chips found on Nano boards.
    private static let vendors: Set<Int> = [0x0403, 0x1A86, 0x10C4, 0x2341, 0x2A03]

    /// Paths of connected serial ports that could be a Nano.
    public static func candidates() -> [String] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kIOSerialBSDServiceValue), &iterator) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iterator) }
        var paths: [String] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let vendor = IORegistryEntrySearchCFProperty(service, kIOServicePlane, "idVendor" as CFString, nil,
                IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)) as? Int
            let path = IORegistryEntryCreateCFProperty(service, kIOCalloutDeviceKey as CFString, nil, 0)?.takeRetainedValue() as? String
            if let vendor, vendors.contains(vendor), let path { paths.append(path) }
        }
        return paths.sorted()
    }
}
