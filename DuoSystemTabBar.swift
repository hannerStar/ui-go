import UIKit
import Combine

/// Duo 上的「系统 TabBar」——只做事件源 + 视觉，不做内容切换。
///
/// 为什么用裸 UITabBar 而不是 UITabBarController：
/// UITabBarController 在 iPhone 上超过 5 个 tab 会自动收进「更多」，显示不了 6 个；
/// 裸 UITabBar 不会，6 个全部渲染。
///
/// 事件流：系统 tabBar(_:didSelect:) -> 拿到 index -> DemoCustomTabBar.select(_:)
/// （切换逻辑仍在原自定义 TabBar 里，系统只负责转发）。
final class DuoSystemTabBar: UIView {

    private let tabBar = UITabBar()
    private let customButton = UIButton(type: .system)

    private let customTabBar: DemoCustomTabBar
    private var cancellable: AnyCancellable?

    init(customTabBar: DemoCustomTabBar, environment: DuoEnvironment) {
        self.customTabBar = customTabBar
        super.init(frame: .zero)

        tabBar.delegate = self
        tabBar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tabBar)
        addSubview(customButton)
        NSLayoutConstraint.activate([
            tabBar.topAnchor.constraint(equalTo: topAnchor),
            tabBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            tabBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            tabBar.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        customButton.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        customButton.addTarget(self, action: #selector(customTapped), for: .touchUpInside)

        cancellable = environment.statePublisher
            .sink { [weak self] state in self?.apply(state) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 展开竖屏（全平展开 + 竖屏）→ 6 个全系统；其余 Duo 状态 → 5 系统 + 1 自定义。
    ///
    /// 若「展开竖屏」在你项目里的判定不是下面这一行（比如用 fold 方向判），只改这一处。
    static func isSixTabMode(_ state: DuoViewState) -> Bool {
        state.isResolved
            && state.isDuo
            && !state.isActive                 // 全平展开，无激活折痕
            && state.size.height > state.size.width   // 竖屏
    }

    private func apply(_ state: DuoViewState) {
        isHidden = !state.isDuo                // 非 Duo 用原自定义 TabBar
        guard state.isDuo else { return }

        let six = Self.isSixTabMode(state)
        let count = six ? 6 : 5

        var items: [UITabBarItem] = []
        for (i, it) in DemoCustomTabBar.items.enumerated() where i < count {
            items.append(UITabBarItem(
                title: it.title,
                image: UIImage(systemName: it.systemImage),
                tag: i
            ))
        }
        tabBar.items = items
        // 同步当前选中高亮
        let idx = min(customTabBar.selectedIndex, count - 1)
        tabBar.selectedItem = items[idx]

        customButton.isHidden = six
        updateCustomButtonFrame()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateCustomButtonFrame()
    }

    /// 自定义 button 占第 6 个槽位（5 个系统 + 1 自定义 = 6 等分）。
    /// 横屏侧栏（竖栏在右、自定义在最下）的摆放需按你的真实布局再调，这里只给底部 bar 的占位。
    private func updateCustomButtonFrame() {
        guard !customButton.isHidden else { return }
        let count = tabBar.items?.count ?? 5
        let slot = bounds.width / CGFloat(count + 1)
        customButton.frame = CGRect(
            x: bounds.width - slot,
            y: 0,
            width: slot,
            height: bounds.height
        )
    }

    @objc private func customTapped() {
        customTabBar.select(5)   // 第 6 个（index 5）始终是自定义那个
    }
}

extension DuoSystemTabBar: UITabBarDelegate {
    func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
        customTabBar.select(item.tag)   // 系统点击 → 转发给原自定义 tab
    }
}
