import UIKit

/// 占位：由所属页面组替换成真实实现（类名与 init 签名保持不变，其它页面按这里调用）。
final class MobilePartitionLandingViewController: UIViewController {
    init(partition: LandingPartition) {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = BiliUI.canvas
    }
}
