import PhotosUI
import SwiftUI

struct SketchView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let slotId: UUID

    @StateObject private var camera = CameraController()

    @State private var image: UIImage?
    @State private var contourImage: UIImage?
    @State private var scale: Double = 1
    @State private var baseScale: Double = 1
    @State private var rotation: Double = 0
    @State private var baseRotation: Double = 0
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero
    @State private var opacity: Double = 0.5
    @State private var flipped = false
    @State private var gray = false
    @State private var locked = false
    @State private var gridOn = false
    @State private var gridCols: Double = 4
    @State private var contourOn = false
    @State private var contourDetail: Double = 0.5

    @State private var zoomOpen = false
    @State private var timerOpen = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var toast: String?
    @State private var focusRing: CGPoint?
    @State private var sessionSeconds: Double = 0
    @State private var savedSession: Double = 0
    @State private var loaded = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var slot: Slot? { store.slots.first { $0.id == slotId } }

    // MARK: экран

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(controller: camera)
                .ignoresSafeArea()
            overlayLayer
            gestureLayer
            VStack(spacing: 0) {
                topBar
                Spacer()
                bottomPanel
            }
            if let p = focusRing {
                Circle()
                    .stroke(Color.white, lineWidth: 2)
                    .frame(width: 72, height: 72)
                    .position(p)
                    .allowsHitTesting(false)
            }
            if !camera.authorized {
                VStack(spacing: 12) {
                    Text("Нужен доступ к камере, чтобы показывать бумагу под картинкой")
                        .multilineTextAlignment(.center)
                    Button("Открыть настройки") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(24)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .padding(32)
            }
            if let t = toast {
                Text(t)
                    .font(.subheadline)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                    .allowsHitTesting(false)
            }
        }
        .environment(\.colorScheme, .dark)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            load()
            camera.start()
        }
        .onDisappear {
            saveSession()
            commit()
            camera.stop()
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active { saveSession() }
        }
        .onChange(of: pickerItem) { item in
            guard let item = item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let ui = UIImage(data: data) {
                    await MainActor.run {
                        store.setImage(ui, for: slotId)
                        image = store.loadImage(slotId)
                        resetPosition()
                        contourImage = nil
                        contourOn = false
                        pickerItem = nil
                    }
                }
            }
        }
        .onChange(of: controlsKey) { _ in commit() }
        .onReceive(ticker) { _ in
            if scenePhase == .active { sessionSeconds += 1 }
        }
    }

    // MARK: картинка поверх камеры

    private var shownImage: UIImage? {
        contourOn ? (contourImage ?? image) : image
    }

    private var overlayLayer: some View {
        GeometryReader { geo in
            if let shown = shownImage {
                Image(uiImage: shown)
                    .resizable()
                    .scaledToFit()
                    .grayscale(gray ? 1 : 0)
                    .opacity(opacity)
                    .overlay {
                        if gridOn { GridLines(cols: Int(gridCols)) }
                    }
                    .scaleEffect(x: flipped ? -scale : scale, y: scale)
                    .rotationEffect(.degrees(rotation))
                    .offset(offset)
                    .scaleEffect(camera.zoom)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }

    // MARK: жесты: двигать, растягивать, вращать и нажимать для фокуса

    private var gestureLayer: some View {
        Color.clear
            .contentShape(Rectangle())
            .ignoresSafeArea()
            .gesture(
                DragGesture()
                    .onChanged { v in
                        guard !locked else { return }
                        let z = Double(max(camera.zoom, 0.1))
                        offset = CGSize(
                            width: baseOffset.width + v.translation.width / z,
                            height: baseOffset.height + v.translation.height / z
                        )
                    }
                    .onEnded { _ in
                        guard !locked else { return }
                        baseOffset = offset
                        commit()
                    }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { m in
                        guard !locked else { return }
                        scale = min(8, max(0.2, baseScale * Double(m)))
                    }
                    .onEnded { _ in
                        guard !locked else { return }
                        baseScale = scale
                        commit()
                    }
            )
            .simultaneousGesture(
                RotationGesture()
                    .onChanged { a in
                        guard !locked else { return }
                        rotation = baseRotation + a.degrees
                    }
                    .onEnded { _ in
                        guard !locked else { return }
                        baseRotation = rotation
                        commit()
                    }
            )
            .simultaneousGesture(
                SpatialTapGesture().onEnded { v in
                    camera.focus(atLayerPoint: v.location)
                    focusRing = v.location
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { focusRing = nil }
                }
            )
    }

    // MARK: верхняя строка

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                dismiss()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text(slot?.name ?? "Ячейка").lineLimit(1)
                }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.55))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            if locked {
                Image(systemName: "lock.fill")
                    .padding(9)
                    .background(Color.black.opacity(0.55))
                    .clipShape(Circle())
            }
            Spacer()
        }
        .foregroundColor(.white)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: нижняя панель

    private var bottomPanel: some View {
        VStack(spacing: 10) {
            if timerOpen {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Этот подход: " + formatClock(sessionSeconds))
                            .font(.title3.weight(.bold))
                        Text("Всего в ячейке: " + formatDuration((slot?.totalSeconds ?? 0) + sessionSeconds - savedSession))
                            .font(.caption)
                            .opacity(0.7)
                    }
                    Spacer()
                }
            }
            if image == nil {
                Text("Выбери картинку, которую хочешь нарисовать")
                    .font(.subheadline)
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Text("Выбрать фото")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(accent)
                        .foregroundColor(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            } else {
                HStack {
                    Text("Прозрачность").font(.footnote)
                    Slider(value: $opacity, in: 0.1...1)
                }
                if gridOn {
                    HStack {
                        Text("Клеток: \(Int(gridCols))").font(.footnote)
                        Slider(value: $gridCols, in: 2...12, step: 1)
                    }
                }
                if contourOn {
                    HStack {
                        Text("Детали").font(.footnote)
                        Slider(value: $contourDetail, in: 0...1) { editing in
                            if !editing { makeContour() }
                        }
                    }
                }
            }
            if zoomOpen { zoomPanel }
            tools
        }
        .foregroundColor(.white)
        .padding(14)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .padding(8)
    }

    private var zoomPanel: some View {
        VStack(spacing: 6) {
            HStack {
                Text("Лупа ×" + String(format: "%.1f", Double(camera.zoom)))
                    .font(.footnote)
                Slider(value: zoomSliderValue, in: logMinZoom...logMaxZoom)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(zoomMarks, id: \.self) { p in
                        Button {
                            camera.setZoom(p)
                        } label: {
                            Text(markLabel(p) + "×")
                                .font(.footnote.weight(.medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(abs(camera.zoom - p) < 0.05 ? accent : Color.white.opacity(0.15))
                                .foregroundColor(abs(camera.zoom - p) < 0.05 ? .black : .white)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
        }
    }

    private var logMinZoom: Double {
        Double(log(max(camera.minZoom, 0.1)))
    }

    private var logMaxZoom: Double {
        max(logMinZoom + 0.01, Double(log(max(camera.maxZoom, 0.1))))
    }

    private var zoomSliderValue: Binding<Double> {
        Binding<Double>(
            get: { Double(log(max(camera.zoom, 0.1))) },
            set: { camera.setZoom(CGFloat(exp($0))) }
        )
    }

    private var zoomMarks: [CGFloat] {
        var marks: [CGFloat] = []
        if camera.minZoom < 0.95 { marks.append(camera.minZoom) }
        let candidates: [CGFloat] = [1, 2, 3, 5, 10, 20]
        for p in candidates where p <= camera.maxZoom + 0.01 { marks.append(p) }
        return marks
    }

    private func markLabel(_ p: CGFloat) -> String {
        abs(p - p.rounded()) < 0.05 ? String(Int(p.rounded())) : String(format: "%.1f", Double(p))
    }

    private var tools: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                Group {
                if camera.hasTorch {
                    ToolButton(icon: camera.torchOn ? "flashlight.on.fill" : "flashlight.off.fill", title: "Свет", active: camera.torchOn) {
                        camera.toggleTorch()
                    }
                }
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    ToolLabel(icon: "photo", title: "Фото", active: false, tint: nil)
                }
                ToolButton(icon: locked ? "lock.fill" : "lock.open.fill", title: locked ? "Снять" : "Замок", active: locked) {
                    locked.toggle()
                }
                ToolButton(icon: "scribble", title: "Контур", active: contourOn) {
                    contourOn.toggle()
                    if contourOn && contourImage == nil { makeContour() }
                }
                ToolButton(icon: "circle.lefthalf.filled", title: "Ч/Б", active: gray) {
                    gray.toggle()
                }
                }
                Group {
                ToolButton(icon: "square.grid.3x3", title: "Сетка", active: gridOn) {
                    gridOn.toggle()
                }
                ToolButton(icon: "arrow.left.and.right", title: "Отразить", active: flipped) {
                    flipped.toggle()
                }
                ToolButton(icon: "plus.magnifyingglass", title: "Лупа", active: zoomOpen || abs(camera.zoom - 1) > 0.05) {
                    zoomOpen.toggle()
                }
                ToolButton(icon: "camera", title: "Снимок", active: false) {
                    camera.capture { img in
                        UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
                        showToast("Снимок сохранён в «Фото»")
                    }
                }
                ToolButton(
                    icon: "checkmark.circle",
                    title: (slot?.done ?? false) ? "Вернуть" : "Готово",
                    active: slot?.done ?? false,
                    tint: (slot?.done ?? false) ? Color(red: 0, green: 0.9, blue: 0.46) : nil
                ) {
                    let nowDone = !(slot?.done ?? false)
                    store.update(slotId) { $0.done = nowDone }
                    showToast(nowDone ? "Рисунок завершён" : "Вернул в работу")
                }
                ToolButton(icon: "timer", title: "Таймер", active: timerOpen) {
                    timerOpen.toggle()
                }
                }
            }
        }
    }

    // MARK: сохранение

    /// Всё, что меняется кнопками и ползунками (положение сохраняется после жеста)
    private var controlsKey: [Double] {
        [opacity, flipped ? 1 : 0, gray ? 1 : 0, locked ? 1 : 0, gridOn ? 1 : 0, gridCols, contourOn ? 1 : 0, contourDetail]
    }

    private func currentState() -> SlotState {
        SlotState(
            scale: scale,
            rotation: rotation,
            offsetX: offset.width,
            offsetY: offset.height,
            opacity: opacity,
            flipped: flipped,
            gray: gray,
            locked: locked,
            gridOn: gridOn,
            gridCols: gridCols,
            contourOn: contourOn,
            contourDetail: contourDetail
        )
    }

    private func commit() {
        guard loaded else { return }
        store.update(slotId) { $0.state = currentState() }
    }

    private func load() {
        guard !loaded, let slot = slot else { return }
        image = store.loadImage(slotId)
        let s = slot.state
        scale = s.scale
        baseScale = s.scale
        rotation = s.rotation
        baseRotation = s.rotation
        offset = CGSize(width: s.offsetX, height: s.offsetY)
        baseOffset = offset
        opacity = s.opacity
        flipped = s.flipped
        gray = s.gray
        locked = s.locked
        gridOn = s.gridOn
        gridCols = s.gridCols
        contourOn = s.contourOn
        contourDetail = s.contourDetail
        loaded = true
        store.update(slotId) { $0.lastVisit = Date() }
        if contourOn { makeContour() }
    }

    private func resetPosition() {
        scale = 1
        baseScale = 1
        rotation = 0
        baseRotation = 0
        offset = .zero
        baseOffset = .zero
        opacity = 0.5
        flipped = false
        gray = false
        locked = false
        gridOn = false
        commit()
    }

    private func saveSession() {
        let delta = sessionSeconds - savedSession
        guard delta >= 1 else { return }
        savedSession = sessionSeconds
        store.update(slotId) { $0.totalSeconds += delta }
    }

    private func makeContour() {
        guard let source = image else { return }
        let detail = contourDetail
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Contour.make(from: source, detail: detail)
            DispatchQueue.main.async { contourImage = result }
        }
    }

    private func showToast(_ text: String) {
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if toast == text { toast = nil }
        }
    }
}

// MARK: мелкие элементы

struct GridLines: View {
    let cols: Int

    var body: some View {
        GeometryReader { geo in
            Path { p in
                let w = geo.size.width
                let h = geo.size.height
                let cell = w / CGFloat(max(cols, 1))
                for i in 0...max(cols, 1) {
                    let x = CGFloat(i) * cell
                    p.move(to: CGPoint(x: x, y: 0))
                    p.addLine(to: CGPoint(x: x, y: h))
                }
                var y: CGFloat = 0
                while y <= h + 0.5 {
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: w, y: y))
                    y += cell
                }
            }
            .stroke(Color(red: 1, green: 0.32, blue: 0.32).opacity(0.85), lineWidth: 1.2)
        }
    }
}

struct ToolLabel: View {
    let icon: String
    let title: String
    let active: Bool
    let tint: Color?

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundColor(tint ?? (active ? accent : .white))
            Text(title)
                .font(.system(size: 10))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .frame(width: 62, height: 56)
        .background(active ? accent.opacity(0.22) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct ToolButton: View {
    let icon: String
    let title: String
    var active = false
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ToolLabel(icon: icon, title: title, active: active, tint: tint)
        }
        .buttonStyle(.plain)
    }
}
