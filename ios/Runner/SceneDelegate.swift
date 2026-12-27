import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  #if XCONNECT_UI_AUTOMATION
  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    UIApplication.shared.isIdleTimerDisabled = true
  }

  override func sceneWillResignActive(_ scene: UIScene) {
    UIApplication.shared.isIdleTimerDisabled = false
    super.sceneWillResignActive(scene)
  }
  #endif
}
