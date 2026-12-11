import Flutter
import UIKit
import UniformTypeIdentifiers

class SceneDelegate: FlutterSceneDelegate {
  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    for context in connectionOptions.urlContexts {
      EntryFileReceiver.shared.receive(context.url)
    }
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    let otherURLs = Set(URLContexts.filter { !EntryFileReceiver.shared.receive($0.url) })
    if !otherURLs.isEmpty { super.scene(scene, openURLContexts: otherURLs) }
  }
}

final class EntryFileReceiver: NSObject, UIDocumentPickerDelegate {
  static let shared = EntryFileReceiver()
  private enum PickerMode { case importing, exporting }

  private var files: [String] = []
  private var pickedCopies: [String: URL] = [:]
  private var channel: FlutterMethodChannel?
  private var pendingPicker: (controller: UIDocumentPickerViewController, mode: PickerMode, result: FlutterResult)?
  private let worker = DispatchQueue(label: "entrynote.file-import", qos: .userInitiated)

  func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "entries/entry_files", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "takeFiles":
        result(self.files)
        self.files.removeAll()
      case "saveFile":
        let arguments = call.arguments as? [String: String]
        self.saveFile(arguments?["path"], result: result)
      case "pickImportFile":
        let arguments = call.arguments as? [String: String]
        self.pickImportFile(arguments?["extension"], result: result)
      case "releaseImportFile":
        let arguments = call.arguments as? [String: String]
        if let path = arguments?["path"], let copy = self.pickedCopies.removeValue(forKey: path) {
          try? FileManager.default.removeItem(at: copy)
        }
        result(nil)
      case "availableImportBytes":
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        let capacity = url.flatMap {
          (try? $0.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity
        }
        result(capacity)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func saveFile(_ path: String?, result: @escaping FlutterResult) {
    guard let path = path, FileManager.default.fileExists(atPath: path) else {
      result(FlutterError(code: "save_failed", message: nil, details: nil))
      return
    }
    let picker = UIDocumentPickerViewController(forExporting: [URL(fileURLWithPath: path)], asCopy: true)
    present(picker, mode: .exporting, result: result)
  }

  private func pickImportFile(_ fileExtension: String?, result: @escaping FlutterResult) {
    let type: UTType
    switch fileExtension {
    case "entrynote":
      type = UTType("app.entrynote.entry") ?? .data
    case "zip":
      type = .zip
    default:
      result(FlutterError(code: "picker_failed", message: nil, details: nil))
      return
    }
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [type], asCopy: true)
    present(picker, mode: .importing, result: result)
  }

  private func present(_ picker: UIDocumentPickerViewController, mode: PickerMode, result: @escaping FlutterResult) {
    guard pendingPicker == nil else {
      result(FlutterError(code: "picker_busy", message: nil, details: nil))
      return
    }
    guard let root = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?
            .keyWindow?.rootViewController else {
      result(FlutterError(code: "picker_unavailable", message: nil, details: nil))
      return
    }
    var presenter = root
    while let presented = presenter.presentedViewController { presenter = presented }
    picker.delegate = self
    picker.isModalInPresentation = true
    pendingPicker = (picker, mode, result)
    presenter.present(picker, animated: true)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    finishPicker(controller, url: urls.first)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finishPicker(controller, url: nil)
  }

  private func finishPicker(_ controller: UIDocumentPickerViewController, url: URL?) {
    guard let pending = pendingPicker, pending.controller === controller else { return }
    pendingPicker = nil
    switch pending.mode {
    case .exporting:
      pending.result(url != nil)
    case .importing:
      if let url = url {
        // Only remove copies returned by UIKit inside EntryNote's temporary directory.
        let copy = url.resolvingSymlinksInPath()
        let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
        if copy.path.hasPrefix(temporary.hasSuffix("/") ? temporary : temporary + "/") {
          pickedCopies[url.path] = copy
        }
      }
      pending.result(url?.path)
    }
  }

  @discardableResult
  func receive(_ url: URL) -> Bool {
    guard url.isFileURL, url.pathExtension.lowercased() == "entrynote" else { return false }
    worker.async {
      let access = url.startAccessingSecurityScopedResource()
      defer { if access { url.stopAccessingSecurityScopedResource() } }
      let destination = FileManager.default.temporaryDirectory
        .appendingPathComponent("entrynote-incoming-\(UUID().uuidString).entrynote")
      var path = ""
      let coordinator = NSFileCoordinator()
      var coordinationError: NSError?
      coordinator.coordinate(readingItemAt: url, options: [], error: &coordinationError) { source in
        do {
          let values = try source.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
          guard values.isRegularFile == true, let size = values.fileSize,
                size <= 520 * 1024 * 1024 else {
            throw CocoaError(.fileReadCorruptFile)
          }
          try FileManager.default.copyItem(at: source, to: destination)
          path = destination.path
        } catch {
          try? FileManager.default.removeItem(at: destination)
        }
      }
      let received = path
      DispatchQueue.main.async {
        self.files.append(received)
        self.channel?.invokeMethod("fileReady", arguments: nil)
      }
    }
    return true
  }
}
