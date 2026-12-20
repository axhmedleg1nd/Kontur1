import SwiftUI
import UIKit

/// Положение картинки и настройки внутри одной ячейки
struct SlotState: Codable, Equatable {
    var scale: Double = 1
    var rotation: Double = 0
    var offsetX: Double = 0
    var offsetY: Double = 0
    var opacity: Double = 0.5
    var flipped = false
    var gray = false
    var locked = false
    var gridOn = false
    var gridCols = 4.0
    var contourOn = false
    var contourDetail = 0.5
}

struct Slot: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var done = false
    var lastVisit: Date? = nil
    var totalSeconds: Double = 0
    var hasImage = false
    var state = SlotState()
}

final class Store: ObservableObject {
    @Published var slots: [Slot] = []
    private let dir: URL
    private let indexURL: URL

    init() {
        dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        indexURL = dir.appendingPathComponent("index.json")
        load()
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let list = try? JSONDecoder().decode([Slot].self, from: data) else { return }
        slots = list
    }

    private func save() {
        if let data = try? JSONEncoder().encode(slots) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }

    func imageURL(_ id: UUID) -> URL {
        dir.appendingPathComponent("slot_\(id.uuidString).jpg")
    }

    func loadImage(_ id: UUID) -> UIImage? {
        UIImage(contentsOfFile: imageURL(id).path)
    }

    func setImage(_ image: UIImage, for id: UUID) {
        let fixed = image.normalized(maxSide: 2048)
        if let data = fixed.jpegData(compressionQuality: 0.92) {
            try? data.write(to: imageURL(id), options: .atomic)
        }
        update(id) {
            $0.hasImage = true
            $0.state = SlotState()
        }
    }

    @discardableResult
    func addSlot(name: String) -> UUID {
        let slot = Slot(name: name.isEmpty ? "Ячейка" : name)
        slots.append(slot)
        save()
        return slot.id
    }

    func update(_ id: UUID, _ change: (inout Slot) -> Void) {
        guard let i = slots.firstIndex(where: { $0.id == id }) else { return }
        change(&slots[i])
        save()
    }

    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: imageURL(id))
        slots.removeAll { $0.id == id }
        save()
    }
}

extension UIImage {
    /// Исправляет поворот фото и уменьшает до maxSide
    func normalized(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        let k = min(1, maxSide / longest)
        let newSize = CGSize(width: size.width * k, height: size.height * k)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            self.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

func formatDuration(_ seconds: Double) -> String {
    let total = Int(seconds)
    let h = total / 3600
    let m = (total % 3600) / 60
    if h > 0 { return "\(h) ч \(m) мин" }
    if m > 0 { return "\(m) мин" }
    return total > 0 ? "\(total) сек" : "0 мин"
}

func formatClock(_ seconds: Double) -> String {
    let total = Int(seconds)
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
    return String(format: "%02d:%02d", m, s)
}
