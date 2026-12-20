import AVFoundation
import UIKit

/// Камера: превью, фонарик, зум (включая 0.5x, если есть сверхширокая), фокус по нажатию, снимок
final class CameraController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    weak var previewLayer: AVCaptureVideoPreviewLayer?

    @Published var authorized = true
    @Published var minZoom: CGFloat = 1
    @Published var maxZoom: CGFloat = 1
    @Published var zoom: CGFloat = 1          // то, что видит человек: 0.5, 1, 2, 5...
    @Published var torchOn = false
    @Published var hasTorch = false

    private let photoOutput = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "kontur.camera")
    private var device: AVCaptureDevice?
    private var base: CGFloat = 1             // значение videoZoomFactor, которое соответствует 1x
    private var photoCompletion: ((UIImage) -> Void)?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            run()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async {
                    self.authorized = ok
                    if ok { self.run() }
                }
            }
        default:
            authorized = false
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
        if torchOn { setTorch(false) }
    }

    private func run() {
        queue.async {
            if self.session.inputs.isEmpty { self.configure() }
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        let types: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera
        ]
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .back)
        guard let dev = discovery.devices.first,
              let input = try? AVCaptureDeviceInput(device: dev),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }
        session.addInput(input)
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        session.commitConfiguration()
        device = dev

        // у телефона с сверхширокой камерой 1x находится не в начале шкалы зума
        var b: CGFloat = 1
        if dev.constituentDevices.contains(where: { $0.deviceType == .builtInUltraWideCamera }) {
            b = CGFloat(dev.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue ?? 1)
        }
        base = b
        do {
            try dev.lockForConfiguration()
            dev.videoZoomFactor = b
            dev.unlockForConfiguration()
        } catch {}

        let lowest = dev.minAvailableVideoZoomFactor / b
        let highest = min(dev.maxAvailableVideoZoomFactor, 30 * b) / b
        DispatchQueue.main.async {
            self.authorized = true
            self.minZoom = lowest
            self.maxZoom = highest
            self.zoom = 1
            self.hasTorch = dev.hasTorch
        }
    }

    // MARK: зум

    func setZoom(_ display: CGFloat) {
        guard let dev = device else { return }
        let target = max(dev.minAvailableVideoZoomFactor, min(dev.maxAvailableVideoZoomFactor, display * base))
        queue.async {
            do {
                try dev.lockForConfiguration()
                dev.videoZoomFactor = target
                dev.unlockForConfiguration()
            } catch {}
        }
        zoom = target / base
    }

    // MARK: фокус

    func focus(atLayerPoint point: CGPoint) {
        guard let layer = previewLayer, let dev = device else { return }
        let p = layer.captureDevicePointConverted(fromLayerPoint: point)
        queue.async {
            do {
                try dev.lockForConfiguration()
                if dev.isFocusPointOfInterestSupported {
                    dev.focusPointOfInterest = p
                    dev.focusMode = .autoFocus
                }
                if dev.isExposurePointOfInterestSupported {
                    dev.exposurePointOfInterest = p
                    dev.exposureMode = .autoExpose
                }
                dev.unlockForConfiguration()
            } catch {}
        }
        // через несколько секунд снова включаем постоянную автонавидку
        queue.asyncAfter(deadline: .now() + 4) {
            do {
                try dev.lockForConfiguration()
                if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus }
                if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
                dev.unlockForConfiguration()
            } catch {}
        }
    }

    // MARK: фонарик

    func toggleTorch() {
        setTorch(!torchOn)
    }

    private func setTorch(_ on: Bool) {
        guard let dev = device, dev.hasTorch else { return }
        queue.async {
            do {
                try dev.lockForConfiguration()
                dev.torchMode = on ? .on : .off
                dev.unlockForConfiguration()
            } catch {}
        }
        torchOn = on
    }

    // MARK: снимок

    func capture(_ completion: @escaping (UIImage) -> Void) {
        photoCompletion = completion
        let settings = AVCapturePhotoSettings()
        queue.async {
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        guard error == nil,
              let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else { return }
        DispatchQueue.main.async {
            self.photoCompletion?(image)
            self.photoCompletion = nil
        }
    }
}
