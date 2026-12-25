import Flutter
import UIKit

/// Forwards `UISceneDelegate` events to Flutter's
/// `FlutterPluginSceneLifeCycleDelegate` when the app is built with Flutter
/// 3.41+ (which introduced scene life-cycle support).
///
/// The Flutter class is looked up dynamically and invoked through selectors so
/// this file keeps compiling and running with older Flutter SDKs where scene
/// life-cycle support does not exist yet.
private final class FlutterSceneLifeCycleBridge {
  let delegate: NSObject

  init?() {
    guard
      let delegateClass = NSClassFromString("FlutterPluginSceneLifeCycleDelegate") as? NSObject.Type
    else {
      return nil
    }
    delegate = delegateClass.init()
  }

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    typealias Fn = @convention(c) (
      AnyObject, Selector, UIScene, UISceneSession, UIScene.ConnectionOptions
    ) -> Void
    guard
      let (implementation, selector) = implementation(
        Fn.self,
        selectorName: "scene:willConnectToSession:options:"
      )
    else {
      return
    }
    implementation(delegate, selector, scene, session, connectionOptions)
  }

  func forwardSceneEvent(_ selectorName: String, _ scene: UIScene) {
    typealias Fn = @convention(c) (AnyObject, Selector, UIScene) -> Void
    guard
      let (implementation, selector) = implementation(Fn.self, selectorName: selectorName)
    else {
      return
    }
    implementation(delegate, selector, scene)
  }

  func openURLContexts(_ URLContexts: Set<UIOpenURLContext>, in scene: UIScene) {
    typealias Fn = @convention(c) (AnyObject, Selector, UIScene, NSSet) -> Void
    guard
      let (implementation, selector) = implementation(
        Fn.self,
        selectorName: "scene:openURLContexts:"
      )
    else {
      return
    }
    implementation(delegate, selector, scene, URLContexts as NSSet)
  }

  func continueUserActivity(_ userActivity: NSUserActivity, in scene: UIScene) {
    typealias Fn = @convention(c) (AnyObject, Selector, UIScene, NSUserActivity) -> Void
    guard
      let (implementation, selector) = implementation(
        Fn.self,
        selectorName: "scene:continueUserActivity:"
      )
    else {
      return
    }
    implementation(delegate, selector, scene, userActivity)
  }

  func performActionForShortcutItem(
    _ shortcutItem: UIApplicationShortcutItem,
    in windowScene: UIWindowScene,
    completionHandler: @escaping (Bool) -> Void
  ) {
    typealias Fn = @convention(c) (
      AnyObject, Selector, UIWindowScene, UIApplicationShortcutItem, @convention(block) (Bool) -> Void
    ) -> Void
    guard
      let (implementation, selector) = implementation(
        Fn.self,
        selectorName: "windowScene:performActionForShortcutItem:completionHandler:"
      )
    else {
      completionHandler(false)
      return
    }
    let block: @convention(block) (Bool) -> Void = { completionHandler($0) }
    implementation(delegate, selector, windowScene, shortcutItem, block)
  }

  private func implementation<Fn>(
    _ type: Fn.Type,
    selectorName: String
  ) -> (Fn, Selector)? {
    let selector = NSSelectorFromString(selectorName)
    guard delegate.responds(to: selector), let imp = delegate.method(for: selector) else {
      return nil
    }
    return (unsafeBitCast(imp, to: Fn.self), selector)
  }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?

  private let sceneLifeCycleBridge = FlutterSceneLifeCycleBridge()

  /// Exposed to Objective-C with the selector Flutter uses to find a scene's
  /// life-cycle delegate (see `FlutterSceneLifeCycleProvider`).
  @objc(sceneLifeCycleDelegate)
  var sceneLifeCycleDelegate: AnyObject? {
    sceneLifeCycleBridge?.delegate
  }

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let windowScene = scene as? UIWindowScene {
      let window = UIWindow(windowScene: windowScene)
      let flutterViewController = FlutterViewController()
      window.rootViewController = flutterViewController
      self.window = window
      GeneratedPluginRegistrant.register(with: flutterViewController)
      window.makeKeyAndVisible()
    }

    sceneLifeCycleBridge?.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  func sceneDidDisconnect(_ scene: UIScene) {
    sceneLifeCycleBridge?.forwardSceneEvent("sceneDidDisconnect:", scene)
  }

  func sceneWillEnterForeground(_ scene: UIScene) {
    sceneLifeCycleBridge?.forwardSceneEvent("sceneWillEnterForeground:", scene)
  }

  func sceneDidBecomeActive(_ scene: UIScene) {
    sceneLifeCycleBridge?.forwardSceneEvent("sceneDidBecomeActive:", scene)
  }

  func sceneWillResignActive(_ scene: UIScene) {
    sceneLifeCycleBridge?.forwardSceneEvent("sceneWillResignActive:", scene)
  }

  func sceneDidEnterBackground(_ scene: UIScene) {
    sceneLifeCycleBridge?.forwardSceneEvent("sceneDidEnterBackground:", scene)
  }

  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    sceneLifeCycleBridge?.openURLContexts(URLContexts, in: scene)
  }

  func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    sceneLifeCycleBridge?.continueUserActivity(userActivity, in: scene)
  }

  func windowScene(
    _ windowScene: UIWindowScene,
    performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) {
    guard let sceneLifeCycleBridge else {
      completionHandler(false)
      return
    }
    sceneLifeCycleBridge.performActionForShortcutItem(
      shortcutItem,
      in: windowScene,
      completionHandler: completionHandler
    )
  }
}
