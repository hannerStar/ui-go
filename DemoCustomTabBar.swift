import UIKit

/// 占位：原自定义 TabBar 的 6 项定义（title / icon）。
/// 现由 DuoSystemTabBarController 复用 `items` 作为系统 tab 的数据源；
/// 内容切换仍由原结构负责——系统侧只把 index 通过 onSelect 转发回来。
final class DemoCustomTabBar: UIView {

    struct Item {
        let title: String
        let systemImage: String
    }

    /// 6 个 item 的定义（占位，换成你真实的 title / icon / identifier）
    static let items: [Item] = [
        Item(title: "首页", systemImage: "house"),
        Item(title: "发现", systemImage: "safari"),
        Item(title: "消息", systemImage: "message"),
        Item(title: "购物", systemImage: "cart"),
        Item(title: "我的", systemImage: "person"),
        Item(title: "更多", systemImage: "ellipsis"),
    ]

    /// 选中回调：真正的切换逻辑接在这里
    var onSelect: ((Int) -> Void)?

    private(set) var selectedIndex: Int = 0

    /// 系统 TabBar 转发点击的入口；也供自身（非 Duo 形态）调用。
    func select(_ index: Int) {
        guard index >= 0, index < Self.items.count else { return }
        selectedIndex = index
        onSelect?(index)
    }
}
