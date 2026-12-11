import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var platformChannel: FlutterMethodChannel?

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "IPCamPlatform")!
    platformChannel = FlutterMethodChannel(name: "local.ipcam/desktop", binaryMessenger: registrar.messenger())
    platformChannel?.setMethodCallHandler { [weak self] call, result in
      do {
        switch call.method {
        case "isTV": result(false)
        case "captureDirectory": result(try self?.captures().path)
        case "setFullscreen": result(nil) // Flutter controls system chrome.
        case "setKeepAwake":
          UIApplication.shared.isIdleTimerDisabled = call.arguments as? Bool == true
          result(nil)
        case "beginDiscovery", "endDiscovery": result(nil)
        case "shareCapture":
          guard let self, let path = call.arguments as? String else {
            result(FlutterError(code: "capture", message: "Capture unavailable.", details: nil)); return
          }
          let file = URL(fileURLWithPath: path).resolvingSymlinksInPath()
          let folder = try self.captures().resolvingSymlinksInPath()
          guard file.deletingLastPathComponent() == folder,
                FileManager.default.fileExists(atPath: file.path),
                var presenter = self.rootController else {
            result(FlutterError(code: "capture", message: "Capture unavailable.", details: nil)); return
          }
          while let next = presenter.presentedViewController { presenter = next }
          let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
          if let popover = sheet.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
          }
          presenter.present(sheet, animated: true)
          result(nil)
        default: result(FlutterMethodNotImplemented)
        }
      } catch {
        result(FlutterError(code: "storage", message: "Local storage could not be opened.", details: nil))
      }
    }
  }

  private var rootController: UIViewController? {
    UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }.first(where: { $0.isKeyWindow })?.rootViewController
  }

  private func captures() throws -> URL {
    let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                            appropriateFor: nil, create: true)
    var folder = root.appendingPathComponent("IPCam/Captures", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
      attributes: [.protectionKey: FileProtectionType.complete])
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try folder.setResourceValues(values)
    return folder
  }
}
