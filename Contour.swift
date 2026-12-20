import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// Контур картинки: чёрные линии на прозрачном фоне
enum Contour {
    private static let context = CIContext()

    static func make(from image: UIImage, detail: Double) -> UIImage? {
        guard let input = CIImage(image: image) else { return nil }
        let longest = max(input.extent.width, input.extent.height)
        let k = min(1, 1200 / longest)
        let scaled = input.transformed(by: CGAffineTransform(scaleX: k, y: k))

        let mono = CIFilter.photoEffectMono()
        mono.inputImage = scaled

        let blur = CIFilter.gaussianBlur()
        blur.inputImage = mono.outputImage
        blur.radius = Float(2.4 - detail * 1.8)

        let edges = CIFilter.edges()
        edges.inputImage = blur.outputImage?.cropped(to: scaled.extent)
        edges.intensity = Float(2 + detail * 8)

        let toAlpha = CIFilter.maskToAlpha()
        toAlpha.inputImage = edges.outputImage

        let invert = CIFilter.colorInvert()
        invert.inputImage = toAlpha.outputImage

        guard let out = invert.outputImage,
              let cg = context.createCGImage(out, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
