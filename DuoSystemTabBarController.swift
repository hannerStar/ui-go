//
//  DuoSystemTabBarController.swift
//  swift duo
//
//  Duo 上的「系统 TabBar 控制器」：用 UITabBarController + UITab 承载，
//  从而拿到 iOS 26 的浮动（Liquid Glass）外观与侧栏形态；两者都不是裸 UITabBar 能提供的。
//
//  两种形态随 Duo 状态切换：
//  · 展开竖屏（全平展开 + 竖屏）：6 个系统 tab，`mode = .tabBar`（底部浮动条）。
//  · 其余 Duo 形态（折弯 / 横屏）：5 个系统 tab + 1 个自定义「更多」，
//    `mode = .tabSidebar`（侧栏），自定义由 UITabAccessory 挂在侧栏底部承载。
//
//  本类不接管内容，只做「点击转发 + 提供空导航容器」：
//  · 每个 tab 的根 VC 是一个空的 DuoNavController（占位，不带内容）；
//  · 点击 tab / 配件后，只把 index 通过 onSelect 转发给原结构；
//  · 原结构把内容 push 进当前 tab 的 nav（selectedNavController），push 后即显示系统返回按钮。
//
//  取舍（已确认）：
//  · UITabBarController 始终有一个选中项 —— 接受该系统语义。
//  · 自定义不再作为第 6 个 tab，改由底部配件承载。
//

import UIKit
import Combine

@available(iOS 18.0, *)
final class DuoSystemTabBarController: UITabBarController {

    // MARK: - 数据源
    /// tab 定义：复用原有 6 项（前 5 个系统 tab + 第 6 个「更多」）。
    private let items = DemoCustomTabBar.items

    /// 非竖屏形态下系统 tab 的数量（第 6 个交给底部配件）。
    private let sidebarTabCount = 5

    private let environment: DuoEnvironment
    private var cancellable: AnyCancellable?

    /// 当前是否竖屏 6-tab 形态。
    private(set) var isSixTabMode = false

    // MARK: - 对外转发（原结构接这里）
    /// 点击 tab、或侧栏底部配件「更多」时回调，index 即被点的项（「更多」= sidebarTabCount）。
    /// 本类只负责转发，显示什么内容由原结构决定。
    var onSelect: ((Int) -> Void)?

    /// 当前选中 tab 的导航容器。原结构把内容 push 进这里；push 后由系统显示返回按钮。
    var selectedNavController: DuoNavController? {
        selectedViewController as? DuoNavController
    }

    // MARK: - Init
    init(environment: DuoEnvironment) {
        self.environment = environment
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        cancellable = environment.statePublisher
            .sink { [weak self] state in self?.apply(state) }
    }

    // MARK: - 状态 → 形态
    /// 展开竖屏（全平展开 + 竖屏）→ 6 个全系统；其余 → 5 系统 + 1 配件。
    /// 判定口径与原 DuoSystemTabBar 一致；若项目里另有口径，只改这一处。
    static func isSixTabMode(_ state: DuoViewState) -> Bool {
        state.isResolved
            && state.isDuo
            && !state.isActive
            && state.size.height > state.size.width
    }

    private func apply(_ state: DuoViewState) {
        let six = Self.isSixTabMode(state)
        guard six != isSixTabMode || tabs.isEmpty else { return }
        isSixTabMode = six
        rebuild(six: six)
    }

    private func rebuild(six: Bool) {
        let count = six ? items.count : sidebarTabCount

        var newTabs: [UITab] = []
        for index in 0..<count {
            let item = items[index]
            newTabs.append(UITab(
                title: item.title,
                image: UIImage(systemName: item.systemImage),
                identifier: "duo.tab.\(index)",
                viewControllerProvider: { [weak self] _ in
                    self?.makeRootViewController() ?? UIViewController()
                }
            ))
        }

        // 竖屏用底部浮动条，其余用侧栏（Duo 展开后为 .regular 宽度，等效 iPad 的侧栏）。
        mode = six ? .tabBar : .tabSidebar

        // UITabBarController 必有一个选中项：切换 tab 数量时把选中项夹在有效范围内。
        let previous = selectedIndex
        tabs = newTabs
        selectedIndex = min(max(previous, 0), count - 1)

        updateBottomAccessory(customShown: !six)
    }

    /// 每个 tab 的根 VC：一个不带内容的空导航容器。
    /// 内容由原结构在选中后 push 进来（见 selectedNavController）。
    private func makeRootViewController() -> UIViewController {
        DuoNavController(rootViewController: EmptyTabRootViewController(), environment: environment)
    }

    // MARK: - 底部配件（iOS 26）
    /// 自定义「更多」由 UITabAccessory 承载，挂在 tab bar / 侧栏底部，随系统动效与外观。
    private func updateBottomAccessory(customShown: Bool) {
        guard #available(iOS 26.0, *) else { return }
        setBottomAccessory(customShown ? UITabAccessory(contentView: makeMoreButton()) : nil, animated: false)
    }

    private func makeMoreButton() -> UIButton {
        let item = items[sidebarTabCount]   // 第 6 项：自定义「更多」
        var config = UIButton.Configuration.plain()
        config.title = item.title
        config.image = UIImage(systemName: item.systemImage)
        config.imagePadding = 6
        let button = UIButton(configuration: config)
        button.addTarget(self, action: #selector(moreTapped), for: .touchUpInside)
        return button
    }

    @objc private func moreTapped() { onSelect?(sidebarTabCount) }
}

// MARK: - 点击转发（只传 index，不碰内容）
@available(iOS 18.0, *)
extension DuoSystemTabBarController: UITabBarControllerDelegate {

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        onSelect?(selectedIndex)   // 系统只告诉我们点了哪个，内容交给原结构
    }
}

// MARK: - tab 的空根 VC（占位，等原结构 push 内容）
private final class EmptyTabRootViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
    }
}
