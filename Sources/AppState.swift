import SwiftUI

// MARK: - App state

final class AppState: ObservableObject {
    @Published var pinned = false
    @Published var focusTick = 0
    @Published var busy = false          // true while Settings or the editor is open (prevents auto-hide)
    var wantSettings = false
}
