import CoreGraphics
import Darwin

/// Brightness of the Mac's own screen. There is no public API, so this is nil if Apple removes the private one.
enum BuiltInDisplay {
    private typealias Get = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (UInt32, Float) -> Int32

    private static let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let get: Get? = dlsym(library, "DisplayServicesGetBrightness").map { unsafeBitCast($0, to: Get.self) }
    private static let set: Set? = dlsym(library, "DisplayServicesSetBrightness").map { unsafeBitCast($0, to: Set.self) }

    private static var id: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    static var brightness: Float? {
        guard let id, let get else { return nil }
        var value: Float = 0
        return get(id, &value) == 0 ? value : nil
    }

    static func setBrightness(_ value: Float) -> Bool {
        guard let id, let set else { return false }
        return set(id, min(max(value, 0), 1)) == 0
    }
}
