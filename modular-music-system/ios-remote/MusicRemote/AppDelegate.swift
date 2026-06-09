//
//  AppDelegate.swift
//  MusicRemote
//
//  Minimal UIKit app delegate. Built for iOS 12 so it runs on the iPhone 5s
//  (which cannot go past iOS 12.5.7 and therefore cannot use SwiftUI).
//
import UIKit

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions:
                     [UIApplication.LaunchOptionsKey: Any]?) -> Bool {

        // Keep the screen awake while acting as a remote (optional, nice-to-have).
        application.isIdleTimerDisabled = false

        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = RemoteViewController()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}
