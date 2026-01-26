import SwiftUI
import AppKit

struct SimpleTaskbarView: View {
    var body: some View {
        HStack {
            Text("MacDock Test")
                .foregroundColor(.white)
                .padding()
        }
        .frame(height: 48)
        .frame(maxWidth: .infinity)
        .background(Color.blue.opacity(0.8))
    }
}
