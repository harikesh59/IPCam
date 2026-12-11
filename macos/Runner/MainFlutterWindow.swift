import Cocoa
import FlutterMacOS
import IOKit.pwr_mgt

class MainFlutterWindow: NSWindow {
  private var wakeAssertion: IOPMAssertionID = 0
  private var fullScreenObservers: [NSObjectProtocol] = []
  private var desktopChannel: FlutterMethodChannel?

  private func capturesFolder() throws -> URL {
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    var folder = support.appendingPathComponent("IPCam/Captures", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try folder.setResourceValues(values)
    return folder
  }

  private func keepAwake(_ enabled: Bool) throws {
    if enabled && wakeAssertion == 0 {
      let status = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
        IOPMAssertionLevel(kIOPMAssertionLevelOn), "IPCam local monitoring" as CFString, &wakeAssertion)
      if status != kIOReturnSuccess { throw NSError(domain: "IPCam", code: Int(status)) }
    } else if !enabled && wakeAssertion != 0 {
      IOPMAssertionRelease(wakeAssertion)
      wakeAssertion = 0
    }
  }

  func prepareForExit(_ done: @escaping () -> Void) {
    var finished = false
    let finish = {
      if finished { return }
      finished = true
      try? self.keepAwake(false)
      done()
    }
    desktopChannel?.invokeMethod("prepareToQuit", arguments: nil) { _ in finish() }
    DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: finish)
  }

  override func close() { prepareForExit { [weak self] in self?.finishClosing() } }
  private func finishClosing() { super.close() }

  deinit {
    for observer in fullScreenObservers { NotificationCenter.default.removeObserver(observer) }
    if wakeAssertion != 0 { IOPMAssertionRelease(wakeAssertion) }
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.setContentSize(NSSize(width: 1240, height: 820))
    self.minSize = NSSize(width: 720, height: 620)
    self.title = "IPCam"
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)
    desktopChannel = FlutterMethodChannel(name: "local.ipcam/desktop", binaryMessenger: flutterViewController.engine.binaryMessenger)
    desktopChannel?.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(FlutterError(code: "window_closed", message: "Window is unavailable", details: nil)); return }
      do {
        switch call.method {
        case "setFullscreen":
          let desired = call.arguments as? Bool ?? false
          if self.styleMask.contains(.fullScreen) != desired { self.toggleFullScreen(nil) }
          result(nil)
        case "setKeepAwake": try self.keepAwake(call.arguments as? Bool ?? false); result(nil)
        case "recorderExecutable":
          result(Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ipcam-recorder").path)
        case "captureDirectory": result(try self.capturesFolder().path)
        case "showCaptures": NSWorkspace.shared.open(try self.capturesFolder()); result(nil)
        default: result(FlutterMethodNotImplemented)
        }
      } catch { result(FlutterError(code: "local_storage", message: "Local capture storage is unavailable", details: nil)) }
    }

    for name in [NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
      fullScreenObservers.append(NotificationCenter.default.addObserver(forName: name, object: self, queue: .main) { [weak self] _ in
        guard let self = self else { return }
        self.desktopChannel?.invokeMethod("fullscreenChanged", arguments: self.styleMask.contains(.fullScreen))
      })
    }
    super.awakeFromNib()
  }
}
