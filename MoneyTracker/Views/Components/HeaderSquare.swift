import SwiftUI

extension View {
    /// Quadratino delle icone in alto a destra. Lo hanno tutte, tranne ingranaggio e «?».
    func headerSquare() -> some View {
        frame(width: 44, height: 44)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(DS.fog, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}
