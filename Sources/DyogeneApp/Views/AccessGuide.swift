import AppKit
import DyogeneCore
import SwiftUI

/// What Dyogène may open, and how to change it on this version of macOS. From 27.3, it helps the
/// user swap Full Disk Access for the few folders Dyogène can use, or allow those folders in the
/// first place; before, the only choice is Full Disk Access. macOS has no call to change an
/// access, so this window opens the right settings and the user does the rest.
struct AccessGuide: View {
    static let windowID = "access"

    let model: AppModel
    @Environment(\.dismissWindow) private var dismissWindow

    private var hasFullAccess: Bool { model.access.isFull }

    var body: some View {
        Group {
            if model.protection == .perFolder { perFolder } else { allOrNothing }
        }
        .padding(24)
        .frame(width: 540)
        .background(Color.canvas)
        .onAppear { model.refreshAccess() }
    }

    private var allOrNothing: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(hasFullAccess ? "Every folder is open to Dyogène" : "For the full picture")
                .font(Typeface.display(22))
            Text(hasFullAccess
                 ? "Dyogène has Full Disk Access. You can take it back at any time: folders macOS protects are then counted as not seen."
                 : "Folders macOS protects (Mail, Messages, other apps' data) are counted as not seen. On this version of macOS, only Full Disk Access opens them. It is optional.")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Open Privacy Settings") { NSWorkspace.shared.open(DiskAccess.fullAccessSettingsURL) }
                Spacer()
                Button("Done") { dismissWindow(id: Self.windowID) }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var perFolder: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(hasFullAccess ? "Dyogène can open more than it needs" : "Choose what Dyogène may see")
                    .font(Typeface.display(22))
                Text(hasFullAccess
                     ? "It has Full Disk Access: every protected folder, now and later. This version of macOS can allow single folders instead, and these are the ones worth measuring."
                     : "macOS protects some folders. These can take a lot of space; allow the ones you want on the map. The others stay closed and are shown as such.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            folderList

            VStack(alignment: .leading, spacing: 12) {
                if hasFullAccess {
                    step(1, "In Full Disk Access, select Dyogène and click the minus button.",
                         button: "Open Full Disk Access", url: DiskAccess.fullAccessSettingsURL)
                }
                step(hasFullAccess ? 2 : 1,
                     "In Files & Folders, add Dyogène with the plus button, then add each folder above. To reach a hidden folder, copy its path here, then press Shift+Command+G in the folder window and paste.",
                     button: "Open Files & Folders", url: DiskAccess.foldersSettingsURL)
                step(hasFullAccess ? 3 : 2, "Quit Dyogène, open it again and scan.")
            }

            HStack {
                if hasFullAccess {
                    Button("Keep Full Disk Access") {
                        model.keepsFullAccess = true
                        dismissWindow(id: Self.windowID)
                    }
                }
                Spacer()
                Button("Done") { dismissWindow(id: Self.windowID) }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var folderList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(model.advisedFolders) { folder in
                HStack(spacing: 10) {
                    let allowed = model.access.allowedFolders.contains(folder.path)
                    Image(systemName: allowed ? "checkmark.circle.fill" : "folder")
                        .foregroundStyle(allowed ? Color.lanternInk : Color.inkSecondary)
                        .accessibilityLabel(allowed ? "Allowed" : "Folder")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(folder.title).font(.system(size: 12.5, weight: .medium))
                        Text((folder.path as NSString).abbreviatingWithTildeInPath)
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.inkSecondary)
                    }
                    .lineLimit(1)
                    .truncationMode(.middle)
                    Spacer()
                    if let size = folder.size {
                        Text(Format.bytes(size)).font(Typeface.data(12))
                    }
                    Button("Copy Path") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(folder.path, forType: .string)
                    }
                    .controlSize(.small)
                }
                .padding(.vertical, 7)
                .padding(.horizontal, 10)
            }
            if hasFullAccess && !model.advisedFolders.contains(where: { $0.size != nil }) {
                Text("Scan your home folder to see which ones are really heavy on this Mac.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.inkSecondary)
                    .padding(10)
            }
        }
        .background(Color.inset.opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
    }

    private func step(_ number: Int, _ text: String, button: String? = nil, url: URL? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number).")
                .font(Typeface.data(12))
                .foregroundStyle(Color.lanternInk)
            VStack(alignment: .leading, spacing: 6) {
                Text(text)
                    .font(.system(size: 12.5))
                    .fixedSize(horizontal: false, vertical: true)
                if let button, let url {
                    Button(button) { NSWorkspace.shared.open(url) }
                }
            }
        }
    }
}

/// Opens the right place to change the access: the guide where macOS allows single folders,
/// System Settings before that.
struct AccessButton: View {
    let title: String
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(title) {
            if model.protection == .perFolder {
                openWindow(id: AccessGuide.windowID)
            } else {
                NSWorkspace.shared.open(DiskAccess.fullAccessSettingsURL)
            }
        }
    }
}
