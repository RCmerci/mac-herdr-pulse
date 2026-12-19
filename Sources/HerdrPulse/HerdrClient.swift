import Darwin
import Foundation

actor HerdrClient {
    private let path: String

    static let defaultPath = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: ".config/herdr/herdr.sock").path

    init(path: String = ProcessInfo.processInfo.environment["HERDR_SOCKET_PATH"] ?? HerdrClient.defaultPath) {
        self.path = path
    }

    private var socketError: POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    func fetch() throws -> Snapshot {
        try Task.checkCancellation()
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw socketError }
        defer { close(fd) }

        var flag: Int32 = 1
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &flag, socklen_t(MemoryLayout.size(ofValue: flag))) == 0,
              setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0,
              setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0
        else { throw socketError }

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = Array(path.utf8) + [0]
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            throw POSIXError(.ENAMETOOLONG)
        }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { throw socketError }

        let request = #"{"id":"pulse","method":"session.snapshot","params":{}}"# + "\n"
        let written = request.withCString { send(fd, $0, request.utf8.count, 0) }
        guard written >= 0 else { throw socketError }
        guard written == request.utf8.count else { throw POSIXError(.EPIPE) }

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16384)
        let deadline = ContinuousClock.now + .seconds(2)
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            let count = recv(fd, &buffer, buffer.count, 0)
            guard count >= 0 else { throw socketError }
            guard count > 0 else { throw POSIXError(.ECONNRESET) }
            let chunk = buffer.prefix(count)
            if let end = chunk.firstIndex(of: 10) {
                data.append(contentsOf: chunk[..<end])
                return try Snapshot.decode(data)
            }
            data.append(contentsOf: chunk)
        }
        throw POSIXError(.ETIMEDOUT)
    }
}
