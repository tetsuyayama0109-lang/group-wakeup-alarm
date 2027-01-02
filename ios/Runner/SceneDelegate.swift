import Flutter
import UIKit

/// 画面を出す。アプリの中身（エンジン）は、画面がなくても動けるように AppDelegate が先に用意している。
class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let windowScene = scene as? UIWindowScene, let app = UIApplication.shared.delegate as? AppDelegate {
      app.engine.viewController = nil
      let w = UIWindow(windowScene: windowScene)
      w.rootViewController = FlutterViewController(engine: app.engine, nibName: nil, bundle: nil)
      window = w
      w.makeKeyAndVisible()
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}
