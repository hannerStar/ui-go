import UIKit

/// 占位：你原来的自定义 HeaderView（挂在每个业务 VC 的 view 上）。
/// Duo 上返回按钮让位给系统 nav bar，非 Duo 仍用这里的返回按钮。
final class DemoHeaderView: UIView {

    let backButton: UIButton = {
        let b = UIButton(type: .system)
        b.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        return b
    }()

    var onBack: (() -> Void)?

    /// 是否显示返回按钮：Duo 上置 false（用系统返回），非 Duo 置 true。
    var showsBackButton: Bool = false {
        didSet { backButton.isHidden = !showsBackButton }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemBackground
        addSubview(backButton)
        backButton.translatesAutoresizingMaskIntoConstraints = false
        backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        NSLayoutConstraint.activate([
            backButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            backButton.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func backTapped() { onBack?() }
}
