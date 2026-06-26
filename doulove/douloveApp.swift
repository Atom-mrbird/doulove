//
//  douloveApp.swift
//  doulove
//
//  Created by Atom Solution Software on 26.06.2026.
//

import SwiftUI
import CoreData

@main
struct douloveApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
