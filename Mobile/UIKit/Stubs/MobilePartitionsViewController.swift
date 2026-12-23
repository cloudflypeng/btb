import UIKit

/// 分区列表（发现 → 分区，UIKit 版）：页头「分区」+ 11 个分区的列表行；
/// 点一个分区进入该分区的落地页。
final class MobilePartitionsViewController: UIViewController {

    private var model: AppModel { MobileUIShell.shared.model }

    private let contentHost = UIView()
    private var header: LandingHeaderView!
    private var listSignature = "\u{0}"

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = BiliUI.canvas

        header = LandingHeaderView(title: "分区", onBack: { [weak self] in
            self?.goBack()
        })
        view.addSubview(header)

        contentHost.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(contentHost)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            contentHost.topAnchor.constraint(equalTo: header.bottomAnchor),
            contentHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            contentHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            contentHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        armModel()
        render()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    private func goBack() {
        if let nav = navigationController, nav.viewControllers.first !== self {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            _ = self?.model.homeFilter
        }, onChange: { [weak self] in
            self?.armModel()
            self?.render()
        })
    }

    private func render() {
        let currentName = model.homeFilter.title
        guard currentName != listSignature else { return }
        listSignature = currentName

        contentHost.subviews.forEach { $0.removeFromSuperview() }

        let scroll = discoverScrollView()
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0

        let partitions = LandingPartition.all
        for (index, partition) in partitions.enumerated() {
            let row = DiscoverPressControl(cornerRadius: 0) { [weak self] in
                self?.navigationController?.pushViewController(
                    MobilePartitionLandingViewController(partition: partition),
                    animated: true
                )
            }
            row.heightAnchor.constraint(equalToConstant: 52).isActive = true

            let icon = UIImageView(image: UIImage(
                systemName: partition.icon,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
            ))
            icon.tintColor = BiliUI.blue
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false

            let nameLabel = UILabel.bili(partition.name, .bodyMedium, color: BiliUI.ink)
            nameLabel.translatesAutoresizingMaskIntoConstraints = false

            let chevron = UIImageView(image: UIImage(
                systemName: "chevron.right",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
            ))
            chevron.tintColor = BiliUI.ink3
            chevron.contentMode = .scaleAspectFit
            chevron.translatesAutoresizingMaskIntoConstraints = false

            let meta = UIStackView()
            meta.axis = .horizontal
            meta.alignment = .center
            meta.spacing = 8
            meta.translatesAutoresizingMaskIntoConstraints = false
            meta.addArrangedSubview(nameLabel)
            let metaSpacer = UIView()
            metaSpacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
            meta.addArrangedSubview(metaSpacer)
            if currentName == partition.name {
                meta.addArrangedSubview(UILabel.bili("当前", .meta, color: BiliUI.ink3))
            }
            meta.addArrangedSubview(chevron)

            row.addSubview(icon)
            row.addSubview(meta)
            NSLayoutConstraint.activate([
                icon.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16),
                icon.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                icon.widthAnchor.constraint(equalToConstant: 24),
                icon.heightAnchor.constraint(equalToConstant: 24),

                meta.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
                meta.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16),
                meta.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            ])

            row.isAccessibilityElement = true
            row.accessibilityLabel = partition.name
            row.accessibilityTraits = .button

            stack.addArrangedSubview(row)
            if index < partitions.count - 1 {
                stack.addArrangedSubview(discoverHairline(leading: 52))
            }
        }

        discoverPinScrollContent(stack, in: scroll, topInset: 8, bottomInset: 24)
        contentHost.addFilling(scroll)
    }
}
