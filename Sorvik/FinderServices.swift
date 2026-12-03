import AppKit
import SorvikCore

/// Requests from Finder: right-click › Quick Actions/Services ("Extract with Sorvik",
/// "Compress with Sorvik") and Open With › Sorvik on an archive.
@MainActor
final class FinderRequests {
    static let shared = FinderRequests()

    enum Request {
        case extract([URL])
        case compress([URL])
        case open([URL])
    }

    /// Set by `AppState`. Requests that arrive before it exists (app launched by Finder) wait.
    var handler: ((Request) -> Void)? {
        didSet {
            guard let handler else { return }
            let waiting = pending
            pending = []
            waiting.forEach(handler)
        }
    }

    private var pending: [Request] = []

    func send(_ request: Request) {
        if let handler { handler(request) } else { pending.append(request) }
    }
}

/// The object macOS calls for the Services listed under NSServices in Config/Sorvik-Info.plist.
/// Method names must match each NSMessage.
final class FinderServiceProvider: NSObject {
    @objc func extractArchives(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = Self.files(pasteboard)
        MainActor.assumeIsolated { FinderRequests.shared.send(.extract(urls)) }
    }

    @objc func compressFiles(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = Self.files(pasteboard)
        MainActor.assumeIsolated { FinderRequests.shared.send(.compress(urls)) }
    }

    private static func files(_ pasteboard: NSPasteboard) -> [URL] {
        (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }
}
