import Darwin
import Foundation

/// How this version of macOS lets the user open protected folders to an app.
public enum ProtectionModel: Sendable, Equatable {
    /// Before macOS 27.3: Full Disk Access or nothing. Opening another app's data can block on
    /// a permission prompt, so protected folders are not even tried without that access.
    case allOrNothing
    /// macOS 27.3 and later: the user can allow single folders instead of the whole disk. A
    /// folder that is not allowed refuses at once, so each one can simply be tried.
    case perFolder

    public static func of(_ version: OperatingSystemVersion) -> ProtectionModel {
        (version.majorVersion, version.minorVersion) >= (27, 3) ? .perFolder : .allOrNothing
    }

    public static let current = of(ProcessInfo.processInfo.operatingSystemVersion)
}

/// What Dyogène may open among the folders macOS protects. macOS has no call that answers this:
/// it is found by opening folders, without reading them, and closing them at once.
public enum DiskAccess: Sendable, Equatable {
    /// No protected folder at all.
    case none
    /// Only these protected folders (macOS 27.3 and later).
    case folders([String])
    /// Full Disk Access.
    case full

    public var isFull: Bool { self == .full }
    public var allowedFolders: [String] {
        if case .folders(let paths) = self { paths } else { [] }
    }

    /// Folders only Full Disk Access opens, of no use to Dyogène: nobody picks them one by one,
    /// so all of them opening means the whole disk is open.
    static let fullAccessProbes = [
        "Library/Safari", "Library/Cookies", "Library/Suggestions", "Library/Biome", "Library/HomeKit",
        "Library/Application Support/CallHistoryDB", "Library/Application Support/Knowledge",
    ]

    /// Where macOS kept the user's permission database before macOS 27. Later versions moved it
    /// away: a missing file says nothing about the access.
    static let legacyProbe = "Library/Application Support/com.apple.TCC/TCC.db"

    /// The result of opening `path`: nil when it opened, the error otherwise.
    public typealias Opener = @Sendable (_ path: String) -> Int32?

    public static let open: Opener = { path in
        let fd = Darwin.open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else { return errno }
        close(fd)
        return nil
    }

    /// `alsoTry`: folders named to the user earlier, such as an app's container, so an access
    /// given to one of them is noticed too.
    public static func current(home: String = NSHomeDirectory(), model: ProtectionModel = .current,
                               alsoTry: [String] = [], open: Opener = DiskAccess.open) -> DiskAccess {
        if hasFullAccess(home: home, open: open) { return .full }
        guard model == .perFolder else { return .none }
        let usual = AccessAdvice.guardedFolders.map { home + "/" + $0.path }
        let allowed = (usual + alsoTry.filter { !usual.contains($0) }).filter { open($0) == nil }
        return allowed.isEmpty ? .none : .folders(allowed)
    }

    private static func hasFullAccess(home: String, open: Opener) -> Bool {
        switch open(home + "/" + legacyProbe) {
        case nil: return true
        case ENOENT: break
        default: return false
        }
        let answers = fullAccessProbes.map { open(home + "/" + $0) }.filter { $0 != ENOENT }
        // One folder alone could have been allowed by hand, or be unprotected some day.
        return answers.count >= 2 && answers.allSatisfy { $0 == nil }
    }

    /// Full Disk Access in System Settings. The address used before macOS 13 stopped working in
    /// macOS 27.3; this one opens Privacy & Security at the right row.
    public static let fullAccessSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles")!
    /// Files & Folders, where single folders are allowed on macOS 27.3 and later.
    public static let foldersSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_FilesAndFolders")!

    /// Where the user gives access on this version of macOS.
    public static func settingsURL(for model: ProtectionModel) -> URL {
        model == .perFolder ? foldersSettingsURL : fullAccessSettingsURL
    }
}

/// Which protected folders are worth opening to Dyogène: the few that can hold a lot.
public enum AccessAdvice {
    public struct Folder: Sendable, Hashable, Identifiable {
        public let path: String
        public let title: String
        /// Size in the last scan, when that scan could see it.
        public let size: UInt64?
        public var id: String { path }

        public init(path: String, title: String, size: UInt64?) {
            self.path = path
            self.title = title
            self.size = size
        }
    }

    /// Protected folders that can grow large, relative to a home folder.
    static let guardedFolders: [(path: String, title: String)] = [
        (".Trash", "Trash"),
        ("Library/Mail", "Mail"),
        ("Library/Messages", "Messages"),
        ("Library/Application Support/MobileSync", "iPhone and iPad backups"),
    ]

    /// Folders holding one protected folder per app. macOS refuses such a broad choice, so the
    /// large ones inside are named instead.
    static let perAppParents = ["Library/Containers", "Library/Group Containers"]

    static let worthwhile: UInt64 = 200_000_000
    static let maximumPerApp = 6

    /// Whether a scan covered the places protected folders are in: one of a single folder says
    /// nothing about them.
    public static func measures(_ tree: FileTree, home: String) -> Bool {
        tree.index(ofPath: home + "/Library") != nil
    }

    /// The folders to allow. After a scan that saw them, only those that weigh something, the
    /// largest first; before that, the usual ones that exist.
    public static func folders(home: String, tree: FileTree?, access: DiskAccess,
                               exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> [Folder] {
        guard let tree, access.isFull, measures(tree, home: home) else {
            return guardedFolders.map { Folder(path: home + "/" + $0.path, title: $0.title, size: nil) }
                .filter { exists($0.path) }
        }
        let usual = guardedFolders.compactMap { entry -> Folder? in
            let path = home + "/" + entry.path
            guard let index = tree.index(ofPath: path), tree[index].size >= worthwhile || entry.path == ".Trash" else { return nil }
            return Folder(path: path, title: entry.title, size: tree[index].size)
        }
        let perApp = perAppParents.flatMap { parent -> [Folder] in
            guard let index = tree.index(ofPath: home + "/" + parent) else { return [] }
            return tree.visibleChildren(of: index).filter { tree[$0].isDirectory && tree[$0].size >= worthwhile }.map {
                Folder(path: home + "/" + parent + "/" + tree[$0].name, title: tree[$0].name, size: tree[$0].size)
            }
        }
        let largest = perApp.sorted { ($0.size ?? 0) > ($1.size ?? 0) }.prefix(maximumPerApp)
        return (usual + largest).sorted { ($0.size ?? 0) > ($1.size ?? 0) }
    }
}
