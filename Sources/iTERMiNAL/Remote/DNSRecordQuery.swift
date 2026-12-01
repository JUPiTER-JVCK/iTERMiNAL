import Foundation
import dnssd

/// Asks this Mac's resolver for every record of one type for a name, as
/// `DNSTextQuery` does for TXT: through mDNSResponder, so it follows the
/// system's DNS settings, VPNs and caches, and sends nothing a lookup of an
/// address would not. Blocking, with a time limit: call it off the main thread.
enum DNSRecordQuery {
    private final class Box {
        var records: [[UInt8]] = []
        var finished = false
        var wanted: UInt16 = 0
    }

    /// Each record's data, in wire form, for `DNSRecord.parse`. Empty when there
    /// are none, or the time ran out.
    static func records(_ name: String, type: UInt16, timeout: TimeInterval = 5) -> [[UInt8]] {
        let box = Box()
        box.wanted = type
        let context = Unmanaged.passRetained(box)
        defer { context.release() }

        var service: DNSServiceRef?
        let callback: DNSServiceQueryRecordReply = { _, flags, _, error, _, rrtype, _, length, data, _, context in
            guard let context else { return }
            let box = Unmanaged<Box>.fromOpaque(context).takeUnretainedValue()
            // No such record, or no such name: an answer, and the end of it.
            if error != DNSServiceErrorType(kDNSServiceErr_NoError) {
                box.finished = true
                return
            }
            // With intermediates asked for, a CNAME on the way comes too; only
            // the type asked about is kept.
            if flags & DNSServiceFlags(kDNSServiceFlagsAdd) != 0, rrtype == box.wanted, let data, box.records.count < 64 {
                let bytes = UnsafeRawBufferPointer(start: data, count: Int(length))
                box.records.append(Array(bytes))
            }
            if flags & DNSServiceFlags(kDNSServiceFlagsMoreComing) == 0 { box.finished = true }
        }

        let started = DNSServiceQueryRecord(
            &service,
            DNSServiceFlags(kDNSServiceFlagsReturnIntermediates),
            0,
            name,
            type,
            UInt16(kDNSServiceClass_IN),
            callback,
            context.toOpaque()
        )
        guard started == DNSServiceErrorType(kDNSServiceErr_NoError), let service else { return [] }
        defer { DNSServiceRefDeallocate(service) }

        let descriptor = DNSServiceRefSockFD(service)
        guard descriptor >= 0 else { return [] }

        let deadline = Date().addingTimeInterval(timeout)
        while !box.finished {
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 { break }
            var poller = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            let ready = poll(&poller, 1, Int32(min(remaining, 60) * 1000))
            if ready < 0 { break }
            if ready > 0 {
                guard DNSServiceProcessResult(service) == DNSServiceErrorType(kDNSServiceErr_NoError) else { break }
            }
        }
        return box.records
    }

    /// Every type Lookup shows, asked at once, each decoded.
    static func all(_ name: String) -> [(type: DNSRecord.RecordType, records: [DNSRecord])] {
        let types = DNSRecord.RecordType.allCases
        var results = [[DNSRecord]](repeating: [], count: types.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: types.count) { index in
            let found = records(name, type: types[index].rawValue).compactMap { DNSRecord.parse(type: types[index].rawValue, rdata: $0) }
            lock.lock()
            results[index] = found
            lock.unlock()
        }
        return zip(types, results).filter { !$0.1.isEmpty }.map { ($0.0, $0.1) }
    }
}
