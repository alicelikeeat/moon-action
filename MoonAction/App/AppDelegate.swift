import UIKit
import AVFoundation

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        return true
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = GameViewController()
        window.makeKeyAndVisible()
        self.window = window
        if !connectionOptions.urlContexts.isEmpty { importMoves(connectionOptions.urlContexts.map(\.url)) }
    }

    /// «Open with Moon Action» for .moonmove / .moonmoves files from Files or Moon Studio.
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        importMoves(URLContexts.map(\.url))
    }

    private func importMoves(_ urls: [URL]) {
        let moves = urls.filter { ["moonmove", "moonmoves"].contains($0.pathExtension.lowercased()) }
        guard !moves.isEmpty else { return }
        Task { @MainActor in
            var names: [String] = []
            var errors: [String] = []
            for u in moves {
                do { names += try CustomMoves.importFile(u) } catch { errors.append(error.localizedDescription) }
            }
            let zh = L10n.isZH
            let title = errors.isEmpty ? (zh ? "已导入招式" : "Moves imported") : (zh ? "导入失败" : "Import failed")
            let body = errors.isEmpty
                ? names.joined(separator: "、") + (zh ? "\n在「模型鉴赏 › 自定义」里预览，打开「用于战斗」后出现在打击卡里。"
                                                     : "\nPreview them in Viewer › Custom; switch on \"Use in battle\" to use them in strike cards.")
                : errors.joined(separator: "\n")
            let alert = UIAlertController(title: title, message: body, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            var top = self.window?.rootViewController
            while let next = top?.presentedViewController { top = next }
            top?.present(alert, animated: true)
        }
    }
}
