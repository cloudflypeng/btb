import UIKit

/// 首页（UIKit 版）—— 占位，稍后替换。
final class MobileHomeViewController: UIViewController {
    private let shell: MobileUIShell
    init(shell: MobileUIShell) { self.shell = shell; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.bg
        let label = UILabel(text: "首页 UIKit（施工中）", font: AppleUI.font(AppleUI.Typeface.body), color: AppleUI.label2, alignment: .center)
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }
}
