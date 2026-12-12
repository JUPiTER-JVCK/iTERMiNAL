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
        var complete = false
        var truncated = false
    }

    /// Wire records and whether the resolver completed this record type.
    private static func records(_ name: String, type: UInt16, timeout: TimeInterval = 5) -> (wire: [[UInt8]], complete: Bool) {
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
                box.complete = error == DNSServiceErrorType(kDNSServiceErr_NoSuchRecord)
                    || error == DNSServiceErrorType(kDNSServiceErr_NoSuchName)
                box.finished = true
                return
            }
            // With intermediates asked for, a CNAME on the way comes too; only
            // the type asked about is kept.
            if flags & DNSServiceFlags(kDNSServiceFlagsAdd) != 0, rrtype == box.wanted, let data {
                if box.records.count < 64 {
                    let bytes = UnsafeRawBufferPointer(start: data, count: Int(length))
                    box.records.append(Array(bytes))
                } else {
                    box.truncated = true
                }
            }
            if flags & DNSServiceFlags(kDNSServiceFlagsMoreComing) == 0 {
                box.complete = true
                box.finished = true
            }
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
        guard started == DNSServiceErrorType(kDNSServiceErr_NoError), let service else { return ([], false) }
        defer { DNSServiceRefDeallocate(service) }

        let descriptor = DNSServiceRefSockFD(service)
        guard descriptor >= 0 else { return ([], false) }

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
        return (box.records, box.complete && !box.truncated)
    }

    /// Every type Lookup shows, asked at once, each decoded.
    struct Reading {
        var groups: [(type: DNSRecord.RecordType, records: [DNSRecord])]
        var complete: Bool
    }

    static func all(_ name: String) -> Reading {
        let types = DNSRecord.RecordType.allCases
        var results = Array(repeating: (records: [DNSRecord](), complete: false), count: types.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: types.count) { index in
            let result = records(name, type: types[index].rawValue)
            let found = result.wire.compactMap { DNSRecord.parse(type: types[index].rawValue, rdata: $0) }
            lock.lock()
            results[index] = (found, result.complete && found.count == result.wire.count)
            lock.unlock()
        }
        return Reading(
            groups: zip(types, results).filter { !$0.1.records.isEmpty }.map { ($0.0, $0.1.records) },
            complete: results.allSatisfy { $0.complete }
        )
    }
}
