import SwiftUI

struct SettingsView: View {
    @AppStorage("theme") private var theme = 2

    var body: some View {
        Form {
            Section("Тема") {
                Picker("Тема", selection: $theme) {
                    Text("Тёмная").tag(0)
                    Text("Светлая").tag(1)
                    Text("Как в системе").tag(2)
                }
                .pickerStyle(.segmented)
            }
            Section("О приложении") {
                Text("Контур 0.1.0 (iOS)")
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Настройки")
    }
}
