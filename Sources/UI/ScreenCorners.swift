import SwiftUI

/// Black rounded corners at the bottom of the screen, like the ones the display has at the top
struct ScreenBottomCorners: View {
    private enum Side { case left, right }

    /// Adjustable with: defaults write com.macdock.app cornerRadius -float 16
    private var radius: CGFloat {
        let stored = UserDefaults.standard.double(forKey: "cornerRadius")
        return stored > 0 ? CGFloat(min(stored, 40)) : 16
    }

    var body: some View {
        // A continuous corner starts curving about one and a half radii before the edge
        let size = (radius * 1.6).rounded(.up)
        HStack(spacing: 0) {
            corner(.left, size: size)
            Spacer(minLength: 0)
            corner(.right, size: size)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .allowsHitTesting(false) // the buttons underneath stay clickable to the very edge
    }

    private func corner(_ side: Side, size: CGFloat) -> some View {
        let big = size * 4
        let x = side == .left ? 0 : size - big
        let screen = Path(roundedRect: CGRect(x: x, y: size - big, width: big, height: big),
                          cornerSize: CGSize(width: radius, height: radius), style: .continuous).cgPath
        let square = CGPath(rect: CGRect(x: 0, y: 0, width: size, height: size), transform: nil)
        return Path(square.subtracting(screen))
            .fill(Color.black)
            .frame(width: size, height: size)
    }
}
