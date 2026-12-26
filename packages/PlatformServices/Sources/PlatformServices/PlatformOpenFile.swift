import Foundation
#if os(Windows)
import WinSDK
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#endif

public extension PlatformRegularFiles {
    func openFile(_ path: String) throws -> PlatformOpenFile { try PlatformOpenFile.require(path, folder: false) }

    func openFolder(_ path: String) throws -> PlatformOpenFile { try PlatformOpenFile.require(path, folder: true) }
}

public final class PlatformOpenFile {
    public enum Kind { case file, folder, other }

    public let kind: Kind
    public let size: Int
    public let links: Int

    private var position: Int64 = 0

    public func read(upTo count: Int) throws -> Data {
        var data = Data(capacity: min(count, size))
        while data.count < count {
            guard let piece = read(at: position, count: min(1 << 20, count - data.count)) else { throw CocoaError(.fileReadUnknown) }
            if piece.isEmpty { break }
            data.append(contentsOf: piece)
            position += Int64(piece.count)
        }
        return data
    }

    func read(at offset: Int64, count: Int) -> [UInt8]? {
        guard count > 0 else { return [] }
        var bytes = [UInt8](repeating: 0, count: min(count - 1, max(0, size - Int(offset)), 1 << 28) + 1)
        guard let first = PlatformRegularFiles().readChunk(handle, at: offset, count: bytes.count, into: &bytes) else { return nil }
        let isEnd = first < bytes.count && Int(offset) + first >= size
        bytes.removeLast(bytes.count - first)
        while !isEnd, bytes.count < count {
            var piece = [UInt8](repeating: 0, count: min(count - bytes.count, 1 << 16))
            guard let length = PlatformRegularFiles().readChunk(handle, at: offset + Int64(bytes.count), count: piece.count, into: &piece) else { return nil }
            if length == 0 { break }
            bytes += piece[..<length]
        }
        return bytes
    }

    #if os(Windows)
    private let handle: HANDLE
    private let volume: DWORD
    private let identifier: UInt64

    fileprivate static func require(_ path: String, folder: Bool) throws -> PlatformOpenFile {
        let name = path.split { $0 == "/" || $0 == "\\" }.last ?? ""
        guard !path.utf8.contains(0), name.count <= 2 || !name.contains(":") else { throw POSIXError(.ENOENT) }
        let native = nativePath(path)
        let (opened, error) = withExtendedLifetime(native) { (PlatformRegularFiles.openForReading(native), GetLastError()) }
        guard let file = opened.map({ PlatformOpenFile($0) }) else {
            switch Int32(bitPattern: error) {
            case ERROR_FILE_NOT_FOUND, ERROR_PATH_NOT_FOUND: throw POSIXError(.ENOENT)
            case ERROR_ACCESS_DENIED: throw POSIXError(.EACCES)
            default: throw POSIXError(.EIO)
            }
        }
        guard file.kind == .folder || !folder else { throw POSIXError(.ENOTDIR) }
        return file
    }

    static func find(_ path: String, followLinks: Bool = false) -> PlatformOpenFile? {
        PlatformRegularFiles.openForReading(nativePath(path), followLinks: followLinks).map { PlatformOpenFile($0) }
    }

    init(_ file: (handle: HANDLE, info: BY_HANDLE_FILE_INFORMATION?)) {
        let info = file.info ?? BY_HANDLE_FILE_INFORMATION()
        handle = file.handle
        kind = file.info == nil ? .other : info.dwFileAttributes & DWORD(FILE_ATTRIBUTE_DIRECTORY) != 0 ? .folder : .file
        size = Int(info.nFileSizeHigh) << 32 | Int(info.nFileSizeLow)
        links = Int(info.nNumberOfLinks)
        volume = info.dwVolumeSerialNumber
        identifier = UInt64(info.nFileIndexHigh) << 32 | UInt64(info.nFileIndexLow)
    }

    deinit { CloseHandle(handle) }

    func member(_ name: String, of path: String) -> PlatformOpenFile? {
        Self.find((path as NSString).appendingPathComponent(name))
    }

    public func forEachMember(_ body: (_ name: String?, _ open: () -> PlatformOpenFile?) throws -> Void) rethrows -> Bool {
        var folder = [WCHAR](repeating: 0, count: 1 << 15)
        let length = Int(GetFinalPathNameByHandleW(handle, &folder, DWORD(folder.count), 0))
        guard length > 0, length < folder.count else { return false }
        folder.removeLast(folder.count - length)
        if folder.last != 0x5c { folder.append(0x5c) }
        var listing = [UInt64](repeating: 0, count: 1 << 13)
        var query = FileIdBothDirectoryRestartInfo
        while GetFileInformationByHandleEx(handle, query, &listing, DWORD(listing.count * 8)) {
            query = FileIdBothDirectoryInfo
            var entry = 0, next = 0
            repeat {
                next = Int(UInt32(truncatingIfNeeded: listing[entry]))
                let units = Int(listing[entry + 7] >> 32) / 2
                guard next % 8 == 0, units <= (listing.count - entry - 13) * 4 else { return false }
                let name = (0 ..< units).map { WCHAR(truncatingIfNeeded: listing[entry + 13 + $0 / 4] >> ($0 % 4 * 16)) }
                let identifier = listing[entry + 12]
                if name != [0x2e], name != [0x2e, 0x2e] {
                    let text = String(decoding: name, as: UTF16.self)
                    try body(Array(text.utf16) == name ? text : nil) {
                        guard let member = PlatformRegularFiles.openForReading(folder + name + [0]).map({ PlatformOpenFile($0) }), member.volume == volume, member.identifier == identifier else { return nil }
                        return member
                    }
                }
                entry += next / 8
                guard entry <= listing.count - 13 else { return false }
            } while next > 0
        }
        return GetLastError() == DWORD(ERROR_NO_MORE_FILES)
    }
    #else
    private let handle: Int32

    fileprivate static func require(_ path: String, folder: Bool) throws -> PlatformOpenFile {
        guard !path.utf8.contains(0) else { throw POSIXError(.ENOENT) }
        guard let file = find(path, folder: folder) else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return file
    }

    static func find(_ path: String, followLinks: Bool = false, folder: Bool = false) -> PlatformOpenFile? {
        let descriptor = open(path, O_RDONLY | O_CLOEXEC | (followLinks ? 0 : O_NOFOLLOW) | (folder ? O_DIRECTORY : O_NONBLOCK))
        return descriptor >= 0 ? PlatformOpenFile(descriptor) : nil
    }

    private init(_ descriptor: Int32) {
        handle = descriptor
        var info = stat()
        let type = fstat(descriptor, &info) == 0 ? info.st_mode & mode_t(S_IFMT) : 0
        kind = type == mode_t(S_IFREG) ? .file : type == mode_t(S_IFDIR) ? .folder : .other
        size = Int(info.st_size)
        links = Int(info.st_nlink)
    }

    deinit { close(handle) }

    func member(_ name: String, of path: String) -> PlatformOpenFile? {
        let descriptor = openat(handle, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        return descriptor >= 0 ? PlatformOpenFile(descriptor) : nil
    }

    public func forEachMember(_ body: (_ name: String?, _ open: () -> PlatformOpenFile?) throws -> Void) rethrows -> Bool {
        let duplicate = dup(handle)
        guard duplicate >= 0 else { return false }
        guard let directory = fdopendir(duplicate) else {
            close(duplicate)
            return false
        }
        defer { closedir(directory) }
        rewinddir(directory)
        while true {
            errno = 0
            guard let entry = readdir(directory) else { return errno == 0 }
            let name = Self.name(of: &entry.pointee)
            if name == "." || name == ".." { continue }
            try body(name) { name.flatMap { member($0, of: "") } }
        }
    }

    private static func name(of entry: inout dirent) -> String? {
        let characters = Mirror(reflecting: entry.d_name).children.map { $0.value as? CChar ?? 0 }
        guard let length = characters.firstIndex(of: 0), length > 0 else { return nil }
        let bytes = characters[..<length].map { UInt8(bitPattern: $0) }
        let name = String(decoding: bytes, as: UTF8.self)
        return Array(name.utf8) == bytes ? name : nil
    }
    #endif
}
