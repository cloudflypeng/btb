import UIKit

/// 动态图片全屏查看器（`DynamicImageViewer` 的 UIKit 版）。
///
/// 黑底、左右分页、顶部「1 / N」胶囊 + 关闭圆钮；下拉 > 120pt 关闭，否则弹簧回位；
/// 隐藏状态栏。
final class DynamicImageViewerController: UIViewController, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    private let pictures: [DynamicPicture]
    private var current: Int
    private let scrollView = UIScrollView()
    private let counterLabel = UILabel(text: "", font: .systemFont(ofSize: 13, weight: .medium), color: .white)
    private let counterHost = UIView()
    private let closeButton = UIButton(type: .custom)
    private var didScrollInitial = false

    init(pictures: [DynamicPicture], index: Int) {
        self.pictures = pictures
        self.current = min(max(index, 0), max(pictures.count - 1, 0))
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.isPagingEnabled = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.backgroundColor = .clear
        scrollView.delegate = self
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .fill
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stack.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
        ])
        for picture in pictures {
            let page = DynamicViewerPageView(picture: picture)
            stack.addArrangedSubview(page)
            page.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor).isActive = true
        }

        // 顶部计数胶囊
        counterHost.translatesAutoresizingMaskIntoConstraints = false
        counterHost.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        counterHost.layer.cornerRadius = 16
        counterHost.layer.cornerCurve = .continuous
        counterHost.isHidden = pictures.count <= 1
        counterLabel.translatesAutoresizingMaskIntoConstraints = false
        counterHost.addSubview(counterLabel)
        view.addSubview(counterHost)
        NSLayoutConstraint.activate([
            counterLabel.leadingAnchor.constraint(equalTo: counterHost.leadingAnchor, constant: 12),
            counterLabel.trailingAnchor.constraint(equalTo: counterHost.trailingAnchor, constant: -12),
            counterLabel.centerYAnchor.constraint(equalTo: counterHost.centerYAnchor),
            counterHost.heightAnchor.constraint(equalToConstant: 32),
            counterHost.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            counterHost.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
        ])

        // 关闭圆钮
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        closeButton.layer.cornerRadius = 17
        closeButton.layer.cornerCurve = .continuous
        let glyph = UIImageView(image: UIImage(
            systemName: "xmark",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
        ))
        glyph.tintColor = .white
        glyph.contentMode = .scaleAspectFit
        glyph.translatesAutoresizingMaskIntoConstraints = false
        glyph.isUserInteractionEnabled = false
        closeButton.addSubview(glyph)
        NSLayoutConstraint.activate([
            glyph.centerXAnchor.constraint(equalTo: closeButton.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
        ])
        closeButton.addAction(UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        }, for: .touchUpInside)
        closeButton.isAccessibilityElement = true
        closeButton.accessibilityLabel = "关闭"
        closeButton.accessibilityTraits = .button
        view.addSubview(closeButton)
        NSLayoutConstraint.activate([
            closeButton.widthAnchor.constraint(equalToConstant: 34),
            closeButton.heightAnchor.constraint(equalToConstant: 34),
            closeButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            closeButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
        ])

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        view.addGestureRecognizer(pan)

        updateCounter()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard !didScrollInitial, scrollView.bounds.width > 0 else { return }
        didScrollInitial = true
        scrollView.setContentOffset(CGPoint(x: scrollView.bounds.width * CGFloat(current), y: 0), animated: false)
    }

    // MARK: 分页

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let width = scrollView.bounds.width
        guard width > 0, !pictures.isEmpty else { return }
        let page = Int((scrollView.contentOffset.x / width).rounded())
        let clamped = min(max(page, 0), pictures.count - 1)
        if clamped != current {
            current = clamped
            updateCounter()
        }
    }

    private func updateCounter() {
        guard !pictures.isEmpty else {
            counterLabel.text = nil
            return
        }
        counterLabel.text = "\(current + 1) / \(pictures.count)"
    }

    // MARK: 下拉关闭

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: view)
        switch recognizer.state {
        case .changed:
            let offset = max(0, translation.y)
            let scale = offset > 0 ? max(0.85, 1 - offset / 900) : 1
            let cx = scrollView.bounds.midX
            let cy = scrollView.bounds.midY
            var transform = CGAffineTransform(translationX: cx, y: cy + offset)
            transform = transform.scaledBy(x: scale, y: scale)
            transform = transform.translatedBy(x: -cx, y: -cy)
            scrollView.transform = transform
        case .ended, .cancelled, .failed:
            if translation.y > 120, recognizer.state == .ended {
                dismiss(animated: true)
            } else {
                UIView.animate(
                    withDuration: 0.28,
                    delay: 0,
                    usingSpringWithDamping: 0.86,
                    initialSpringVelocity: 0,
                    options: [.allowUserInteraction, .beginFromCurrentState]
                ) {
                    self.scrollView.transform = .identity
                }
            }
        default:
            break
        }
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

// MARK: - 单页图片

/// 单张图片页：async 加载（`BtbImageCache`）→ `scaleAspectFit`；加载中转圈，失败显示 `photo`。
private final class DynamicViewerPageView: UIView {
    private let imageView = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let failure = UIImageView(image: UIImage(
        systemName: "photo",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 32, weight: .light)
    ))

    init(picture: DynamicPicture) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.backgroundColor = .clear
        addFilling(imageView)

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = .white
        spinner.hidesWhenStopped = true
        spinner.startAnimating()
        addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        failure.tintColor = UIColor.white.withAlphaComponent(0.5)
        failure.contentMode = .scaleAspectFit
        failure.translatesAutoresizingMaskIntoConstraints = false
        failure.isHidden = true
        addSubview(failure)
        NSLayoutConstraint.activate([
            failure.centerXAnchor.constraint(equalTo: centerXAnchor),
            failure.centerYAnchor.constraint(equalTo: centerYAnchor),
            failure.widthAnchor.constraint(equalToConstant: 40),
            failure.heightAnchor.constraint(equalToConstant: 40),
        ])

        let pixels = Int((max(UIScreen.main.bounds.width, UIScreen.main.bounds.height) * UIScreen.main.scale).rounded(.up))
        Task { @MainActor [weak self] in
            let image = await BtbImageCache.shared.load(picture.url, pixels: pixels)
            guard let self, !Task.isCancelled else { return }
            self.spinner.stopAnimating()
            if let image {
                self.imageView.image = image
            } else {
                self.failure.isHidden = false
            }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
