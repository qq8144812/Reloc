import Foundation

/// Install-flavour probe. Only used to label diagnostics honestly: a TrollStore / jailbreak
/// install can be expected to accept a locally generated MFi identity, a plain sideload cannot.
public enum RelocPrivilege {

    public static let isPrivilegedInstall: Bool = {
        if entitlementValue("platform-application") as? Bool == true { return true }
        if entitlementValue("com.apple.private.security.no-sandbox") as? Bool == true { return true }
        let markers = [
            "/var/jb",
            "/Applications/TrollStore.app",
            "/Applications/TrollStorePersistenceHelper.app",
            "/usr/lib/libjailbreak.dylib",
            "/var/lib/dpkg/status",
        ]
        for path in markers where FileManager.default.fileExists(atPath: path) {
            return true
        }
        return false
    }()

    /// Reads one entitlement off the current process. Dynamic lookup so the build never
    /// hard-links a private Security symbol; degrades to nil instead of trapping.
    public static func entitlementValue(_ key: String) -> Any? {
        typealias SecTaskRef = CFTypeRef
        typealias CreateFromSelfFn = @convention(c) (CFAllocator?) -> SecTaskRef?
        typealias CopyValueFn = @convention(c) (SecTaskRef?, CFString, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFTypeRef>?

        guard let handle = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY) else {
            return nil
        }
        defer { dlclose(handle) }
        guard let createSym = dlsym(handle, "SecTaskCreateFromSelf"),
              let copySym = dlsym(handle, "SecTaskCopyValueForEntitlement") else {
            return nil
        }
        let create = unsafeBitCast(createSym, to: CreateFromSelfFn.self)
        let copy = unsafeBitCast(copySym, to: CopyValueFn.self)
        guard let task = create(kCFAllocatorDefault) else { return nil }
        var error: Unmanaged<CFError>?
        guard let value = copy(task, key as CFString, &error) else {
            error?.release()
            return nil
        }
        return value.takeRetainedValue()
    }
}
