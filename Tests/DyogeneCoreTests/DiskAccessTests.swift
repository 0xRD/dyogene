import Darwin
import Foundation
import Testing
@testable import DyogeneCore

@Suite struct DiskAccessTests {
    private let home = "/Users/alice"

    /// Opens nothing but `allowed`; `missing` do not exist.
    private func opener(allowed: Set<String> = [], missing: Set<String> = []) -> DiskAccess.Opener {
        { path in missing.contains(path) ? ENOENT : allowed.contains(path) ? nil : EPERM }
    }

    private var legacy: String { home + "/" + DiskAccess.legacyProbe }
    private var probes: Set<String> { Set(DiskAccess.fullAccessProbes.map { home + "/" + $0 }) }

    @Test func singleFoldersStartWithMacOS27Point3() {
        func model(_ major: Int, _ minor: Int) -> ProtectionModel {
            .of(OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0))
        }
        #expect(model(15, 7) == .allOrNothing)
        #expect(model(26, 6) == .allOrNothing)
        #expect(model(27, 2) == .allOrNothing)
        #expect(model(27, 3) == .perFolder)
        #expect(model(27, 10) == .perFolder)
        #expect(model(28, 0) == .perFolder)
    }

    @Test func olderSystemsAnswerThroughThePermissionDatabase() {
        #expect(DiskAccess.current(home: home, model: .allOrNothing, open: opener(allowed: [legacy])) == .full)
        // Folders are never offered there, even if one happens to open.
        #expect(DiskAccess.current(home: home, model: .allOrNothing, open: opener(allowed: [home + "/.Trash"])) == .none)
    }

    @Test func movedDatabaseDoesNotHideFullAccess() {
        #expect(DiskAccess.current(home: home, model: .perFolder, open: opener(allowed: probes, missing: [legacy])) == .full)
    }

    @Test func aFewAllowedFoldersAreNotFullAccess() {
        let allowed: Set = [home + "/Library/Mail", home + "/Library/Safari"]
        let access = DiskAccess.current(home: home, model: .perFolder, open: opener(allowed: allowed, missing: [legacy]))
        #expect(access == .folders([home + "/Library/Mail"]))
        // One probe left on the disk is not enough to conclude.
        let single = DiskAccess.current(home: home, model: .perFolder,
                                        open: opener(allowed: allowed, missing: probes.subtracting(allowed).union([legacy])))
        #expect(!single.isFull)
    }

    @Test func foldersNamedEarlierAreTriedToo() {
        let docker = home + "/Library/Containers/com.docker.docker"
        let access = DiskAccess.current(home: home, model: .perFolder, alsoTry: [docker],
                                        open: opener(allowed: [docker], missing: [legacy]))
        #expect(access.allowedFolders == [docker])
    }

    @Test func onlyOlderSystemsSkipFoldersWithoutTrying() {
        let old = ScanOptions(root: "/tmp", access: .none, model: .allOrNothing)
        #expect(!old.protected.isEmpty)
        #expect(ScanOptions(root: "/tmp", access: .full, model: .allOrNothing).protected.isEmpty)
        #expect(ScanOptions(root: "/tmp", access: .none, model: .perFolder).protected.isEmpty)
    }

    @Test func adviceKeepsTheHeavyFoldersOfAFullScan() throws {
        func folder(_ name: String, _ size: UInt64 = 0, _ folders: [ScannedFolder] = []) -> ScannedFolder {
            var made = ScannedFolder(name: name, flags: [.directory])
            made.folders = folders
            if size > 0 { made.files = [ScannedFile(name: "f", size: size, lastUsed: 1, kind: .other, flags: [], count: 1)] }
            made.finish(parentName: nil)
            return made
        }
        let library = folder("Library", 0, [
            folder("Mail", 5_000_000_000), folder("Messages", 1_000),
            folder("Containers", 0, [folder("com.docker.docker", 9_000_000_000), folder("com.tiny", 10)]),
        ])
        let tree = TreeBuilder.build(root: folder("alice", 0, [library, folder(".Trash", 5)]), rootPath: home, scannedAt: Date())
        let advised = AccessAdvice.folders(home: home, tree: tree, access: .full)
        #expect(advised.map(\.path) == [home + "/Library/Containers/com.docker.docker", home + "/Library/Mail", home + "/.Trash"])
        #expect(advised.first?.size == 9_000_000_000)

        // Nor does a scan of some other folder: the list of an earlier one must be kept.
        #expect(AccessAdvice.measures(tree, home: home))
        #expect(!AccessAdvice.measures(TreeBuilder.build(root: folder("Movies"), rootPath: home + "/Movies", scannedAt: Date()), home: home))

        // A scan that could not look inside says nothing about sizes.
        let blind = AccessAdvice.folders(home: home, tree: tree, access: .none, exists: { $0.hasSuffix("Mail") })
        #expect(blind == [AccessAdvice.Folder(path: home + "/Library/Mail", title: "Mail", size: nil)])
    }
}
