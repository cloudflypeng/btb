import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// 登录二维码（`QRCodeView` 的 UIKit 版）：用 CoreImage 的 `CIFilter.qrCodeGenerator`
/// 把登录链接画成二维码，等比缩放、最近邻采样保持方块锐利；失败时退回 `qrcode` 符号。
final class LoginQRCodeView: UIView {
    init(text: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        if let image = Self.makeImage(text) {
            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFit
            imageView.layer.magnificationFilter = .nearest
            imageView.layer.minificationFilter = .nearest
            imageView.isOpaque = false
            imageView.backgroundColor = .clear
            addFilling(imageView)
        } else {
            let fallback = UIImageView(image: UIImage(
                systemName: "qrcode",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 70, weight: .regular)
            ))
            fallback.contentMode = .scaleAspectFit
            fallback.tintColor = .secondaryLabel
            addFilling(fallback)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    static func makeImage(_ string: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
