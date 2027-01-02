import AVFoundation
import CallKit
import CryptoKit
import Flutter
import PushKit
import PushToTalk
import UIKit
import flutter_callkit_incoming

#if canImport(WebRTC)
import WebRTC
#endif

#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
import SwiftUI
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, PKPushRegistryDelegate, CallkitIncomingAppDelegate {
  /// アプリの中身。画面が出る前（閉じている間の着信やトランシーバー）でも動けるように、起動したらすぐ用意する。
  /// 画面と一緒に作ると、閉じている間に電話が来たとき、着信画面を出す部品がまだ無い。
  lazy var engine = FlutterEngine(name: "wake")
  private var voipRegistry: PKPushRegistry?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    engine.run()
    GeneratedPluginRegistrant.register(with: engine)
    setUpChannels()
    // 電話の着信（VoIP通知）を受け取る。アプリを閉じていても、ロック中でも着信画面が出る
    let registry = PKPushRegistry(queue: DispatchQueue.main)
    registry.delegate = self
    registry.desiredPushTypes = [.voIP]
    voipRegistry = registry
    // トランシーバー：起動したらすぐ用意する（ロック中に声が届いたときも、ここから始まる）
    if #available(iOS 16.0, *) { PttBridge.shared.setUp() }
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
      handle: "WAKE",
      type: 0
    )
    data.appName = "WAKE"
    data.duration = 60000
    data.extra = ["callId": p["callId"] as? String ?? "", "groupId": p["groupId"] as? String ?? "", "from": p["from"] as? String ?? ""] as NSDictionary
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.showCallkitIncoming(data, fromPushKit: true, completion: {
      completion()
    })
  }

  // MARK: 着信画面の操作（CallkitIncomingAppDelegate）。中身はアプリ（lib/calls/callkit.dart）が受ける

  func onAccept(_ call: flutter_callkit_incoming.Call, _ action: CXAnswerCallAction) { action.fulfill() }
  func onDecline(_ call: flutter_callkit_incoming.Call, _ action: CXEndCallAction) { action.fulfill() }
  func onEnd(_ call: flutter_callkit_incoming.Call, _ action: CXEndCallAction) { action.fulfill() }
  func onTimeOut(_ call: flutter_callkit_incoming.Call) {}
  func providerDidReset() {}

  /// ロック中に電話に出たとき、iOS が音を使えるようにした合図を通話の部品に伝える（伝えないと声が出ないことがある）
  func didActivateAudioSession(_ audioSession: AVAudioSession) {
    #if canImport(WebRTC)
    RTCAudioSession.sharedInstance().audioSessionDidActivate(audioSession)
    #endif
  }

  func didDeactivateAudioSession(_ audioSession: AVAudioSession) {
    #if canImport(WebRTC)
    RTCAudioSession.sharedInstance().audioSessionDidDeactivate(audioSession)
    #endif
  }

  private func setUpChannels() {
    let messenger = engine.binaryMessenger
    let channel = FlutterMethodChannel(name: "group_wakeup/alarm", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      WakeAlarmBridge.handle(call, result: result)
    }
    let ptt = FlutterMethodChannel(name: "group_wakeup/ptt", binaryMessenger: messenger)
    if #available(iOS 16.0, *) {
      PttBridge.shared.channel = ptt
      ptt.setMethodCallHandler { call, result in PttBridge.shared.handle(call, result: result) }
    } else {
      ptt.setMethodCallHandler { _, result in result(nil) }
    }
  }
}

/// トランシーバー（Push to Talk、iOS 16 以降）。
/// グループのチャンネルに入っておくと、メンバーが話した声の通知が届いたとき、
/// 何も押さなくても、ロック中でもそのまま声が流れる。
@available(iOS 16.0, *)
final class PttBridge: NSObject, PTChannelManagerDelegate, PTChannelRestorationDelegate {
  static let shared = PttBridge()

  var channel: FlutterMethodChannel?
  private var manager: PTChannelManager?
  private var activeUUID: UUID?
  /// Flutter の準備ができる前に届いた声
  private var pending: [[String: String]] = []
  private var audioActive = false
  /// アプリ（Dart）が受け取れるようになったか
  private var ready = false
  /// iPhoneの「話す」ボタンが押されているか・それをアプリに伝えたか
  private var transmitting = false
  private var startSent = false
  private var groupId: String { UserDefaults.standard.string(forKey: "pttGroupId") ?? "" }
  private var groupName: String { UserDefaults.standard.string(forKey: "pttGroupName") ?? "WAKE" }

  func setUp() {
    Task { @MainActor in
      self.manager = try? await PTChannelManager.channelManager(delegate: self, restorationDelegate: self)
      self.activeUUID = self.manager?.activeChannelUUID
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "join":
      join(groupId: args["groupId"] as? String ?? "", name: args["name"] as? String ?? "グループ")
      result(nil)
    case "pending":
      ready = true
      deliver()
      result(nil)
    case "stopTransmitting":
      if let m = manager, let id = activeUUID { m.stopTransmitting(channelUUID: id) }
      result(nil)
    case "replyTo":
      // 「話す」を押すとだれに届くかを、iPhoneのトランシーバーの画面に出す
      let name = args["name"] as? String
      if let m = manager, let id = activeUUID {
        let title = name.map { "\($0)さんに返事" } ?? groupName
        m.setChannelDescriptor(PTChannelDescriptor(name: title, image: nil), channelUUID: id) { _ in }
      }
      result(nil)
    case "finished":
      if let m = manager, let id = activeUUID {
        m.setActiveRemoteParticipant(nil, channelUUID: id) { _ in }
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// グループID から、いつも同じチャンネルIDを作る
  static func uuid(for groupId: String) -> UUID {
    var b = Array(Insecure.MD5.hash(data: Foundation.Data(groupId.utf8)))
    b[6] = (b[6] & 0x0f) | 0x30
    b[8] = (b[8] & 0x3f) | 0x80
    return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
  }

  private func join(groupId: String, name: String) {
    guard !groupId.isEmpty else { return }
    UserDefaults.standard.set(groupId, forKey: "pttGroupId")
    UserDefaults.standard.set(name, forKey: "pttGroupName")
    Task { @MainActor in
      if self.manager == nil {
        self.manager = try? await PTChannelManager.channelManager(delegate: self, restorationDelegate: self)
      }
      guard let m = self.manager else { return }
      let id = PttBridge.uuid(for: groupId)
      if let current = m.activeChannelUUID {
        if current == id { self.activeUUID = id; return }
        m.leaveChannel(channelUUID: current)
      }
      self.activeUUID = id
      m.requestJoinChannel(channelUUID: id, descriptor: PTChannelDescriptor(name: name, image: nil))
    }
  }

  /// 音を使えるようになったら、話し始める・届いた声を流す
  private func deliver() {
    guard ready, audioActive else { return }
    if transmitting {
      guard !startSent, let ch = channel else { return }
      startSent = true
      ch.invokeMethod("transmit", arguments: ["on": true, "groupId": groupId])
    } else {
      flush()
    }
  }

  private func flush() {
    guard let ch = channel else { return }
    let items = pending
    pending.removeAll()
    for item in items { ch.invokeMethod("talk", arguments: item) }
  }

  // MARK: PTChannelManagerDelegate

  func channelManager(_ channelManager: PTChannelManager, didJoinChannel channelUUID: UUID, reason: PTChannelJoinReason) {
    activeUUID = channelUUID
  }

  func channelManager(_ channelManager: PTChannelManager, didLeaveChannel channelUUID: UUID, reason: PTChannelLeaveReason) {
    if activeUUID == channelUUID { activeUUID = nil }
  }

  /// ロック画面などの「話す」ボタンが押された → 音を使えるようになってから録音を始める（deliver）
  func channelManager(_ channelManager: PTChannelManager, channelUUID: UUID, didBeginTransmittingFrom source: PTChannelTransmitRequestSource) {
    DispatchQueue.main.async {
      self.transmitting = true
      self.deliver()
    }
  }

  func channelManager(_ channelManager: PTChannelManager, channelUUID: UUID, didEndTransmittingFrom source: PTChannelTransmitRequestSource) {
    DispatchQueue.main.async {
      self.transmitting = false
      guard self.startSent else { return }
      self.startSent = false
      // 録音を送り終えるまで、アプリを止めないでもらう
      var task = UIBackgroundTaskIdentifier.invalid
      let end = {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
      }
      task = UIApplication.shared.beginBackgroundTask(expirationHandler: end)
      self.channel?.invokeMethod("transmit", arguments: ["on": false, "groupId": self.groupId])
      DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: end)
    }
  }

  func channelManager(_ channelManager: PTChannelManager, receivedEphemeralPushToken pushToken: Foundation.Data) {
    let token = pushToken.map { String(format: "%02x", $0) }.joined()
    DispatchQueue.main.async { self.channel?.invokeMethod("token", arguments: ["token": token]) }
  }

  /// サーバーから「〇〇さんが話した」という通知が来た → 話している人を出し、声を流す準備をする
  func incomingPushResult(channelManager: PTChannelManager, channelUUID: UUID, pushPayload: [String: Any]) -> PTPushResult {
    let name = pushPayload["activeSpeaker"] as? String ?? "メンバー"
    if let g = pushPayload["groupId"] as? String, let t = pushPayload["talkId"] as? String {
      DispatchQueue.main.async { self.pending.append(["groupId": g, "talkId": t]) }
    }
    return .activeRemoteParticipant(PTParticipant(name: name, image: nil))
  }

  /// iOS が声を流せる状態にした → アプリに声を流してもらう
  func channelManager(_ channelManager: PTChannelManager, didActivate audioSession: AVAudioSession) {
    DispatchQueue.main.async {
      self.audioActive = true
      self.deliver()
    }
  }

  func channelManager(_ channelManager: PTChannelManager, didDeactivate audioSession: AVAudioSession) {
    DispatchQueue.main.async { self.audioActive = false }
  }

  // MARK: PTChannelRestorationDelegate

  func channelDescriptor(restoredChannelUUID channelUUID: UUID) -> PTChannelDescriptor {
    PTChannelDescriptor(name: groupName, image: nil)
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
