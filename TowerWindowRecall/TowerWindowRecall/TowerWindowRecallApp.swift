//
//  TowerWindowRecallApp.swift
//  TowerWindowRecall
//
//  Created by Илья Пугачёв on 03.12.2026.
//

import SwiftUI

@main
struct TowerWindowRecallApp: App {
    @UIApplicationDelegateAdaptor(TowerKeeper.self) private var keeper
    @State private var guideFinished = false

    var body: some Scene {
        WindowGroup {
            ContentView(keeper: keeper, guideFinished: $guideFinished)
        }
    }
}
