import UIKit

/// 占位：你原来的自定义 TabBar（6 个 item）。
/// Duo 上被系统 UITabBar 取代显示，但「点击后切哪个内容」的逻辑仍在这里——
/// 系统 TabBar 只把 index 转发进来，调用 select(_:)，保证行为完全一致。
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
