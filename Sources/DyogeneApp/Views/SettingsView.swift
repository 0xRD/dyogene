import DyogeneCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    let draft = SettingsDraft()

    var body: some View {
        Form {
            Section("Scanning") {
                LabeledContent("Scan") {
                    Text(model.scanRoot).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                }
                LabeledContent("Skip these folders") {
                    VStack(alignment: .leading, spacing: 6) {
                        if model.exclusions.isEmpty {
                            Text("None").foregroundStyle(Color.inkSecondary)
                        }
                        ForEach(model.exclusions, id: \.self) { path in
                            HStack {
                                Text(path).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Button("Remove", systemImage: "minus.circle") {
                                    model.exclusions.removeAll { $0 == path }
                                }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                            }
                        }
                        Button("Add Folder…") { addExclusion() }
                    }
                }
            }
            Section("Privacy") {
                LabeledContent("Protected folders") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(accessStatus)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack {
                            AccessButton(title: accessAction, model: model)
                            Button("Check Again") { model.refreshAccess() }
                        }
                    }
                }
                LabeledContent("Network") {
                    Text("None. Dyogène has no network code: no updates check, no analytics.")
                }
                LabeledContent("Scan results") {
                    Text("Kept in memory only, gone when you quit.")
                }
            }
            Section("Claude skill") {
                LabeledContent("Command line tool") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(Bundle.main.bundlePath + "/Contents/Helpers/dyogene")
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                        Text("Gives names, sizes and dates as JSON. It cannot delete anything. Install the skill with scripts/install-skill.sh from the source folder.")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 520)
    }

    private var accessStatus: String {
        switch model.access {
        case .full where model.canNarrowAccess:
            "Full Disk Access: every folder is open to Dyogène. This version of macOS can allow a few folders instead."
        case .full: "Full Disk Access: every folder you can open is scanned."
        case .folders(let paths): "Allowed: \(paths.map { ($0 as NSString).lastPathComponent }.joined(separator: ", ")). The others are skipped."
        case .none: "Not allowed: folders macOS protects (Mail, Messages, other apps' data) are skipped."
        }
    }

    private var accessAction: String {
        guard model.protection == .perFolder else { return "Open Privacy Settings" }
        return model.access.isFull ? "Use Fewer Folders…" : "Choose Folders…"
    }

    private func addExclusion() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Skip"
        if panel.runModal() == .OK, let url = panel.url, !model.exclusions.contains(url.path) {
            model.exclusions.append(url.path)
        }
    }
}

@Observable final class SettingsDraft {}
