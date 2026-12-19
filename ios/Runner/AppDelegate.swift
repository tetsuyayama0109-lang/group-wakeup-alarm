import Flutter
import PushKit
import UIKit
import flutter_callkit_incoming

#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
import SwiftUI
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, PKPushRegistryDelegate {
  private var voipRegistry: PKPushRegistry?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 電話の着信（VoIP通知）を受け取る。アプリを閉じていても、ロック中でも着信画面が出る
    let registry = PKPushRegistry(queue: DispatchQueue.main)
    registry.delegate = self
    registry.desiredPushTypes = [.voIP]
    voipRegistry = registry
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func pushRegistry(_ registry: PKPushRegistry, didUpdate credentials: PKPushCredentials, for type: PKPushType) {
    let token = credentials.token.map { String(format: "%02x", $0) }.joined()
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP(token)
  }

  func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP("")
  }

  /// サーバーから電話の通知が来たら、すぐにiPhoneの着信画面を出す（出さないとiOSにアプリを止められる）
  func pushRegistry(
    _ registry: PKPushRegistry,
    didReceiveIncomingPushWith payload: PKPushPayload,
    for type: PKPushType,
    completion: @escaping () -> Void
  ) {
    guard type == .voIP else { return completion() }
    let p = payload.dictionaryPayload
    let id = p["id"] as? String ?? UUID().uuidString
    let data = flutter_callkit_incoming.Data(
      id: id,
      nameCaller: p["nameCaller"] as? String ?? "メンバー",
      handle: "グループ目覚まし",
      type: 0
    )
    data.appName = "グループ目覚まし"
    data.duration = 60000
    data.extra = ["callId": p["callId"] as? String ?? "", "groupId": p["groupId"] as? String ?? "", "from": p["from"] as? String ?? ""] as NSDictionary
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.showCallkitIncoming(data, fromPushKit: true, completion: {
      completion()
    })
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WakeAlarmChannel") else { return }
    let channel = FlutterMethodChannel(name: "group_wakeup/alarm", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      WakeAlarmBridge.handle(call, result: result)
    }
  }
}

/// Flutter から呼ばれる、iPhone の本物のアラーム（AlarmKit、iOS 26 以降）。
/// 画面を消していても、マナーモードや集中モードでも鳴る。
enum WakeAlarmBridge {
  static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    #if canImport(AlarmKit)
    guard #available(iOS 26.0, *) else {
      result(FlutterError(code: "unsupported", message: "iOS 26 以降が必要です", details: nil))
      return
    }
    let args = call.arguments as? [String: Any] ?? [:]
    Task {
      do {
        switch call.method {
        case "schedule":
          let ok = try await WakeAlarm.schedule(
            hour: args["hour"] as? Int ?? 7,
            minute: args["minute"] as? Int ?? 0,
            title: args["title"] as? String ?? "起きる時間です",
            wav: (args["wav"] as? FlutterStandardTypedData)?.data
          )
          result(ok)
        case "cancel":
          WakeAlarm.cancel()
          result(true)
        default:
          result(FlutterMethodNotImplemented)
        }
      } catch {
        result(FlutterError(code: "alarm", message: error.localizedDescription, details: nil))
      }
    }
    #else
    result(FlutterError(code: "unsupported", message: "AlarmKit がありません", details: nil))
    #endif
  }
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
struct WakeMetadata: AlarmMetadata {}

@available(iOS 26.0, *)
enum WakeAlarm {
  private static let idKey = "wakeAlarmId"

  /// 毎日 hour:minute に鳴るアラームを入れ直す。wav があれば、その声を鳴らす。
  static func schedule(hour: Int, minute: Int, title: String, wav: Foundation.Data?) async throws -> Bool {
    let manager = AlarmManager.shared
    guard try await manager.requestAuthorization() == .authorized else { return false }
    cancel()

    var sound: AlertConfiguration.AlertSound = .default
    if let wav {
      // 声は Library/Sounds に置く。同じ名前だと古い音が使われることがあるので、毎回名前を変える。
      let fm = FileManager.default
      let dir = fm.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Sounds")
      try fm.createDirectory(at: dir, withIntermediateDirectories: true)
      for f in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] where f.hasPrefix("wake-") {
        try? fm.removeItem(at: dir.appendingPathComponent(f))
      }
      let name = "wake-\(Int(Date().timeIntervalSince1970)).wav"
      try wav.write(to: dir.appendingPathComponent(name))
      sound = .named(name)  // 拡張子まで書かないと標準の音になる、という報告がある
    }

    let alert = AlarmPresentation.Alert(
      title: LocalizedStringResource(stringLiteral: title),
      stopButton: AlarmButton(text: "止める", textColor: .black, systemImageName: "sun.max.fill")
    )
    let attributes = AlarmAttributes<WakeMetadata>(
      presentation: AlarmPresentation(alert: alert),
      metadata: WakeMetadata(),
      tintColor: Color(red: 0.36, green: 0.95, blue: 0.84)
    )
    let schedule = Alarm.Schedule.relative(.init(
      time: .init(hour: hour, minute: minute),
      repeats: .weekly([.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday])
    ))
    let id = UUID()
    let configuration = AlarmManager.AlarmConfiguration<WakeMetadata>.alarm(
      schedule: schedule,
      attributes: attributes,
      sound: sound
    )
    _ = try await manager.schedule(id: id, configuration: configuration)
    UserDefaults.standard.set(id.uuidString, forKey: idKey)
    return true
  }

  static func cancel() {
    guard let s = UserDefaults.standard.string(forKey: idKey), let id = UUID(uuidString: s) else { return }
    try? AlarmManager.shared.cancel(id: id)
    UserDefaults.standard.removeObject(forKey: idKey)
  }
}
#endif
