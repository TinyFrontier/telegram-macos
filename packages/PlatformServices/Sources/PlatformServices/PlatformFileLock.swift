import Foundation
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#elseif os(Windows)
import WinSDK
#endif

public final class PlatformFileLock {
    public typealias Unavailable = PlatformFiles.LockFailure

    #if os(Windows)
    private let handle: HANDLE

    private init(_ handle: HANDLE) { self.handle = handle }

    deinit {
        var range = OVERLAPPED()
        UnlockFileEx(handle, 0, 1, 0, &range)
        CloseHandle(handle)
    }

    public static func hold(_ path: String) throws -> PlatformFileLock? {
        try take(PlatformFiles.open(nativePath(path), access: GENERIC_READ | DWORD(GENERIC_WRITE), sharing: DWORD(FILE_SHARE_READ | FILE_SHARE_WRITE), disposition: OPEN_ALWAYS), waits: false)
    }

    static func take(_ handle: HANDLE?, waits: Bool) throws -> PlatformFileLock? {
        guard let handle else { throw Unavailable.unavailable }
        var range = OVERLAPPED()
        if LockFileEx(handle, DWORD(waits ? LOCKFILE_EXCLUSIVE_LOCK : LOCKFILE_EXCLUSIVE_LOCK | LOCKFILE_FAIL_IMMEDIATELY), 0, 1, 0, &range) { return PlatformFileLock(handle) }
        let isHeld = GetLastError() == DWORD(ERROR_LOCK_VIOLATION)
        CloseHandle(handle)
        guard isHeld else { throw Unavailable.unavailable }
        return nil
    }
    #else
    private let descriptor: Int32

    private init(_ descriptor: Int32) { self.descriptor = descriptor }

    deinit {
        _ = flock(descriptor, LOCK_UN)
        close(descriptor)
    }

    public static func hold(_ path: String) throws -> PlatformFileLock? {
        try take(open(path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600), waits: false)
    }

    static func take(_ descriptor: Int32, waits: Bool) throws -> PlatformFileLock? {
        guard descriptor >= 0 else { throw Unavailable.unavailable }
        while flock(descriptor, waits ? LOCK_EX : LOCK_EX | LOCK_NB) != 0 {
            let reason = errno
            if reason == EINTR { continue }
            close(descriptor)
            guard reason == EWOULDBLOCK else { throw Unavailable.unavailable }
            return nil
        }
        return PlatformFileLock(descriptor)
    }
    #endif
}
