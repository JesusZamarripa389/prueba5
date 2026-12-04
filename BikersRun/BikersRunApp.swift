//
//  BikersRunApp.swift
//  BikersRun
//

import SwiftUI
import SwiftData

@main
struct BikersRunApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
        // aqui se crea la base de datos local (swiftdata) para guardar los corredores
        .modelContainer(for: Corredor.self)
    }
}
