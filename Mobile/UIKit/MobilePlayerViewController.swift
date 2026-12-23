import UIKit

/// 播放页（UIKit 版）—— 占位，稍后替换。
final class MobilePlayerViewController: UIViewController {
    let video: VideoItem
    let model: AppModel
    var onClose: (() -> Void)?
    init(video: VideoItem, model: AppModel) { self.video = video; self.model = model; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let label = UILabel(text: "播放页 UIKit（施工中）", font: AppleUI.font(AppleUI.Typeface.body), color: .white, alignment: .center)
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }
}
