import SwiftUI

extension View {
    /// `onHover` for sidebar rows. Plain hover is accurate now that the sidebar scroll view no longer
    /// takes the toolbar's safe-area inset (GitHub #6).
    func sidebarHover(perform: @escaping (Bool) -> Void) -> some View {
        onHover(perform: perform)
    }
}
