import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: Store
    @State private var tip = Phrases.next(Phrases.tips, key: "used_tips")
    @State private var path: [UUID] = []
    @State private var showNew = false
    @State private var newName = ""
    @State private var renameID: UUID?
    @State private var renameText = ""

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Контур")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundColor(accent)
                    Text(tip)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)

                if store.slots.isEmpty {
                    Text("Здесь пока пусто.\nНажми «+ Ячейка», чтобы начать")
                        .multilineTextAlignment(.center)
                        .foregroundColor(.secondary)
                        .padding(.top, 80)
                }

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(store.slots) { slot in
                        NavigationLink(value: slot.id) {
                            SlotCard(slot: slot)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                renameText = slot.name
                                renameID = slot.id
                            } label: {
                                Label("Переименовать", systemImage: "pencil")
                            }
                            Button {
                                store.update(slot.id) { $0.done.toggle() }
                            } label: {
                                Label(slot.done ? "Вернуть в работу" : "Завершить", systemImage: "checkmark.circle")
                            }
                            Button(role: .destructive) {
                                store.delete(slot.id)
                            } label: {
                                Label("Удалить", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .navigationDestination(for: UUID.self) { id in
                SketchView(slotId: id)
                    .environmentObject(store)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    newName = "Ячейка \(store.slots.count + 1)"
                    showNew = true
                } label: {
                    Text("+ Ячейка")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial)
            }
        }
        .alert("Новая ячейка", isPresented: $showNew) {
            TextField("Название", text: $newName)
            Button("Создать") {
                let id = store.addSlot(name: newName)
                path.append(id)
            }
            Button("Отмена", role: .cancel) {}
        }
        .alert("Название ячейки", isPresented: Binding(
            get: { renameID != nil },
            set: { if !$0 { renameID = nil } }
        )) {
            TextField("Название", text: $renameText)
            Button("Сохранить") {
                if let id = renameID {
                    store.update(id) { $0.name = renameText.isEmpty ? $0.name : renameText }
                }
                renameID = nil
            }
            Button("Отмена", role: .cancel) { renameID = nil }
        }
    }
}

struct SlotCard: View {
    @EnvironmentObject var store: Store
    let slot: Slot

    private var visitText: String {
        guard let d = slot.lastVisit else { return "Ещё не рисовал" }
        return "Был: " + d.formatted(date: .abbreviated, time: .shortened)
    }

    var body: some View {
        let thumb = store.loadImage(slot.id)
        Color(.secondarySystemBackground)
            .aspectRatio(0.8, contentMode: .fit)
            .overlay {
                if let thumb = thumb {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                } else {
                    Text("+")
                        .font(.system(size: 52))
                        .foregroundColor(accent)
                }
            }
            .clipped()
            .overlay(
                LinearGradient(colors: [Color.clear, Color.black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
            )
            .overlay {
                if slot.done {
                    ZStack {
                        Color.black.opacity(0.55)
                        Circle()
                            .fill(Color(red: 0, green: 0.9, blue: 0.46))
                            .frame(width: 72, height: 72)
                            .overlay(
                                Image(systemName: "checkmark")
                                    .font(.system(size: 34, weight: .bold))
                                    .foregroundColor(.white)
                            )
                    }
                }
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(slot.name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    Text(visitText)
                        .font(.caption2)
                        .opacity(0.8)
                        .lineLimit(1)
                    Text("Всего: " + formatDuration(slot.totalSeconds))
                        .font(.caption2)
                        .opacity(0.8)
                        .lineLimit(1)
                }
                .foregroundColor(.white)
                .padding(12)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
    }
}
