import SwiftUI

let accent = Color(red: 0.64, green: 0.55, blue: 0.95)

@main
struct KonturApp: App {
    @StateObject private var store = Store()
    @AppStorage("theme") private var theme = 2          // 0 тёмная, 1 светлая, 2 как в системе
    @State private var showSplash = true
    private let greeting = Phrases.next(Phrases.greetings, key: "used_greetings")

    var scheme: ColorScheme? {
        switch theme {
        case 0: return .dark
        case 1: return .light
        default: return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if showSplash {
                    SplashView(greeting: greeting) {
                        withAnimation(.easeInOut(duration: 0.5)) { showSplash = false }
                    }
                    .transition(.opacity)
                } else {
                    HomeView()
                        .environmentObject(store)
                        .transition(.opacity)
                }
            }
            .tint(accent)
            .preferredColorScheme(scheme)
        }
    }
}

struct SplashView: View {
    let greeting: String
    let onDone: () -> Void

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 28) {
                Image("Cover")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 260)
                Text(greeting)
                    .font(.title2.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                Text("Нажми, чтобы начать")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onDone() }
        .task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            onDone()
        }
    }
}
