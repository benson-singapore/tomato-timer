import SwiftUI

struct ContentView: View {
    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.89, green: 0.27, blue: 0.22))
            Text("25:00")
                .font(.system(size: 32, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color(red: 1, green: 0.97, blue: 0.9))
        }
        .frame(width: 150, height: 150)
        .padding()
    }
}

#Preview { ContentView() }
