import UIKit

/// Bind identity to the displayed view, never to its position in a reusable list.
@MainActor
private final class ProfileTap: UITapGestureRecognizer {
    let mid: Int64?
    let profileName: String
    let avatarURL: URL?
    let bvid: String?
    init(mid: Int64?, name: String, avatarURL: URL?, bvid: String?) {
        self.mid = mid
        self.profileName = name
        self.avatarURL = avatarURL
        self.bvid = bvid
        super.init(target: nil, action: nil)
        addTarget(self, action: #selector(activate))
    }
    @objc private func activate() {
        view?.openProfile(mid: mid, name: profileName, avatarURL: avatarURL, bvid: bvid)
    }
}

extension UIView {
    func bindProfile(mid: Int64?, name: String, avatarURL: URL? = nil, bvid: String? = nil) {
        for case let old as ProfileTap in gestureRecognizers ?? [] {
            if old.mid == mid && old.profileName == name && old.avatarURL == avatarURL && old.bvid == bvid { return }
            removeGestureRecognizer(old)
            accessibilityTraits.remove(.link)
            accessibilityHint = nil
            accessibilityIdentifier = nil
        }
        guard (mid ?? 0) > 0 || bvid?.isEmpty == false else { return }
        isUserInteractionEnabled = true
        isAccessibilityElement = true
        accessibilityTraits.insert(.link)
        accessibilityHint = "查看个人主页"
        if !(self is UILabel) { accessibilityLabel = name.isEmpty ? "用户头像" : name }
        accessibilityIdentifier = "profile.\(mid.map(String.init) ?? bvid ?? "video").\(self is UILabel ? "name" : "avatar")"
        addGestureRecognizer(ProfileTap(mid: mid, name: name, avatarURL: avatarURL, bvid: bvid))
    }

    func openProfile(mid: Int64?, name: String, avatarURL: URL? = nil, bvid: String? = nil) {
        guard window != nil else { return }
        var responder: UIResponder? = self
        while let current = responder, !(current is UIViewController) { responder = current.next }
        guard let host = responder as? UIViewController else { return }
        let binding = gestureRecognizers?.compactMap { $0 as? ProfileTap }.first
        let present: (MobileUPRoute) -> Void = { [weak self, weak host] route in
            guard let self, self.window != nil, let host, host.presentedViewController == nil,
                  host.transitionCoordinator == nil, binding == nil || binding?.view === self else { return }
            let page = MobileUpSpaceViewController(route: route)
            if let nav = host.navigationController ?? host as? UINavigationController {
                guard nav.transitionCoordinator == nil else { return }
                nav.pushViewController(page, animated: true)
            } else {
                let nav = UINavigationController(rootViewController: page)
                page.navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak nav] _ in nav?.dismiss(animated: true) })
                host.present(nav, animated: true)
            }
        }
        if let mid, mid > 0 {
            present(MobileUPRoute(mid: mid, name: name, avatarURL: avatarURL))
        } else if let bvid, !bvid.isEmpty {
            Task { [weak self] in
                let model = MobileUIShell.shared.model
                let info = try? await model.fetchVideoInfo(bvid: bvid)
                guard self?.window != nil, binding == nil || binding?.view === self else { return }
                guard let owner = info?.owner, let id = owner.mid, id > 0 else {
                    model.showToast("暂时无法打开作者主页")
                    return
                }
                present(MobileUPRoute(mid: id, name: owner.name ?? name, avatarURL: MediaURL.normalize(owner.face) ?? avatarURL))
            }
        }
    }
}
