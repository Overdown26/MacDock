import SwiftUI
import AppKit

/// A mounted volume that can be disconnected
struct ExternalDrive: Identifiable, Equatable {
    let url: URL
    let name: String
    let capacity: Int
    var id: URL { url }
}

final class DriveList: ObservableObject {
    @Published private(set) var drives: [ExternalDrive] = []
    @Published private(set) var busy: Set<URL> = []
    @Published private(set) var message: String?
    var onChange: (() -> Void)?

    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
                     NSWorkspace.didRenameVolumeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            })
        }
        refresh()
    }

    deinit {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
    }

    /// External disks, USB sticks, cards and disk images; never the Mac's own disk or network shares
    static func isExternal(path: String, isInternal: Bool?, isEjectable: Bool, isRemovable: Bool, isLocal: Bool) -> Bool {
        guard path != "/", !path.hasPrefix("/System/"), isLocal else { return false }
        return isEjectable || isRemovable || isInternal == false
    }

    func refresh() {
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeIsInternalKey, .volumeIsEjectableKey,
                                         .volumeIsRemovableKey, .volumeIsLocalKey, .volumeTotalCapacityKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys),
                                                         options: [.skipHiddenVolumes]) ?? []
        drives = urls.compactMap { url in
            guard let v = try? url.resourceValues(forKeys: keys),
                  Self.isExternal(path: url.path, isInternal: v.volumeIsInternal,
                                  isEjectable: v.volumeIsEjectable ?? false,
                                  isRemovable: v.volumeIsRemovable ?? false,
                                  isLocal: v.volumeIsLocal ?? false) else { return nil }
            return ExternalDrive(url: url, name: v.volumeName ?? url.lastPathComponent,
                                 capacity: v.volumeTotalCapacity ?? 0)
        }
        onChange?()
    }

    /// Never forced: if files are open the drive stays connected and says so
    func eject(_ drive: ExternalDrive) {
        guard !busy.contains(drive.url) else { return }
        busy.insert(drive.url)
        message = nil
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var failure: String?
            do {
                try NSWorkspace.shared.unmountAndEjectDevice(at: drive.url)
            } catch {
                failure = "Could not eject \(drive.name). Close any files in use and try again."
            }
            DispatchQueue.main.async {
                self?.busy.remove(drive.url)
                self?.message = failure ?? "\(drive.name) can be safely removed."
                self?.refresh()
            }
        }
    }
}

struct EjectView: View {
    static let width: CGFloat = 300

    @ObservedObject var list: DriveList

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("External drives").font(Win11.font(14)).fontWeight(.semibold)
                .padding(.horizontal, 8).padding(.bottom, 4)

            if list.drives.isEmpty {
                Text("No external drives connected").font(Win11.font(12))
                    .foregroundColor(Win11.secondaryText)
                    .padding(.horizontal, 8).padding(.vertical, 6)
            }
            ForEach(list.drives) { drive in
                row(drive)
            }
            if let message = list.message {
                Text(message).font(Win11.font(11)).foregroundColor(Win11.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8).padding(.top, 4)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .win11Card(width: Self.width)
        .onExitCommand { EjectController.shared.close() }
    }

    private func row(_ drive: ExternalDrive) -> some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: drive.url.path))
                .resizable().frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(drive.name).font(Win11.font(13)).lineLimit(1).truncationMode(.middle)
                Text(ByteCountFormatter.string(fromByteCount: Int64(drive.capacity), countStyle: .file))
                    .font(Win11.font(11)).foregroundColor(Win11.secondaryText)
            }
            .contentShape(Rectangle())
            .onTapGesture { NSWorkspace.shared.open(drive.url) }
            .help("Open in Finder")
            Spacer()
            if list.busy.contains(drive.url) {
                ProgressView().controlSize(.small).frame(width: 32, height: 32)
            } else {
                Button { list.eject(drive) } label: {
                    Image(systemName: "eject.fill").font(.system(size: 13))
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: Win11.corner).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: Win11.corner).stroke(Win11.stroke, lineWidth: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Eject \(drive.name)")
                .help("Eject \(drive.name)")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }
}

final class EjectController {
    static let shared = EjectController()

    private let flyout = Flyout()
    private var list: DriveList?

    private init() {}

    func toggle(on screen: NSScreen) {
        guard flyout.shouldOpen() else { return }
        CalendarController.shared.close()
        WeatherController.shared.close()
        let list = DriveList()
        self.list = list
        flyout.open(EjectView(list: list), on: screen)
        // The panel grows or shrinks with the drives and the message
        list.onChange = { [weak self] in
            DispatchQueue.main.async { self?.flyout.resize(on: screen) }
        }
    }

    func close() {
        flyout.close()
        list = nil
    }
}

struct EjectButton: View {
    let screen: NSScreen
    /// Kept up to date by mount and unmount notifications
    @StateObject private var list = DriveList()

    var body: some View {
        Button { EjectController.shared.toggle(on: screen) } label: {
            // Pale while there is nothing to eject
            Image(systemName: "eject.fill").font(.system(size: 13))
                .foregroundColor(Win11.text.opacity(list.drives.isEmpty ? 0.3 : 1))
                .win11Button(width: 30)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Eject")
        .help("Eject external drives")
    }
}
