//
//  DuoMonitorView.swift
//  swift duo
//
//  分层：
//  · DuoMonitorView  —— 只做监听，并转发给 Environment。
//      监听 layoutSubviews / safeAreaInsetsDidChange / traitCollectionDidChange、
//      trait 注册（registerForTraitChanges）、铰链注册（UIHingeInteraction）。
//  · DuoEnvironment   —— 计算 / 发送 / 分发（见 DuoEnvironment.swift）。
//  · 模型与布局度量见 DuoModels.swift。
//
//  流程：监听信号 -> environment.invalidate(reason) -> host.setNeedsLayout()
//        -> layoutSubviews -> environment.updateConstants()（读折痕/遮挡）-> environment.refresh()（发送）
//

import UIKit

// MARK: - DuoMonitorView（只做监听 + 转发）
class DuoMonitorView: UIView {

    /// 计算与分发都交给 Environment
    let environment = DuoEnvironment()

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        environment.host = self

        // iOS 17+：必须显式注册关心的 trait，系统才会在 trait 变化时回调。
        _ = registerForTraitChanges([
            UITraitHorizontalSizeClass.self,
            UITraitVerticalSizeClass.self
        ]) { (view: Self, _) in
            view.environment.invalidate(.trait)
        }

        // 折叠不会改变 bounds，系统也没有 reserved region 变化的回调；
        // 用铰链交互在姿态变化时兜底触发重新布局（不 addInteraction 就收不到通知）。
        addInteraction(UIHingeInteraction { [weak self] _, update in
            self?.environment.hingeStatusDidChange(update.hinge?.status)
        })
    }

    // MARK: - 监听入口（只做转发）
    override func layoutSubviews() {
        super.layoutSubviews()
        environment.updateConstants()   // 读取 UIKit reservedRegions，得到最终折痕 / 遮挡
        environment.refresh()           // 生成 state 并向外发送
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        environment.invalidate(.safeArea)
    }

    /// iOS 17 起该回调已被 registerForTraitChanges 取代（这里关心的 sizeClass 早已注册）；
    /// 保留只为兜住未注册的 trait。两条路都汇聚到同一个 invalidate，不构成第二个状态来源。
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        environment.invalidate(.trait)
    }
}

// MARK: - DuoMonitorView 适配（UIKit 的具体 API 拼写只出现在这里）
extension DuoMonitorView: DuoEnvironmentHost {

    var duoSize: CGSize { bounds.size }

    var duoSafeAreaInsets: UIEdgeInsets { safeAreaInsets }

    var duoTraitCollection: UITraitCollection { traitCollection }

    /// 读取 reserved regions，并转换成与 UIKit 解耦的描述
    func duoReservedRegions(_ kind: DuoReservedRegionKind) -> [DuoReservedRegion] {
        let regions: [UIView.ReservedRegion]
        switch kind {
        case .division:
            regions = reservedRegions(kind: .division, options: .includeInactive)
        case .occlusion:
            regions = reservedRegions(kind: .occlusion, options: .includeInactive)
        }
        return regions.map { DuoReservedRegion(frame: $0.frame, isActive: $0.isActive) }
    }

    func duoSetNeedsLayout() {
        setNeedsLayout()
    }
}
