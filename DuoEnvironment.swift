//
//  DuoEnvironment.swift
//  swift duo
//
//  Duo 环境：计算 / 发送 / 分发都在这。
//  · 读取宿主的 reservedRegions，生成 DuoViewState；
//  · 通过 Combine 向外发送状态；
//  · 执行 Duo / 非 Duo 分发。
//  · 通过 DuoEnvironmentHost 协议，只向宿主索取它需要的最小信息，与 UIKit 解耦。
//  · 判断来源只有一处：reservedRegions。设备能否折叠（存在 division 区域，含 inactive）
//    与窗口当前是否分屏（division 区域 active）都由它推导，不另设开关，避免状态不一致。
//

import UIKit
import Combine

// MARK: - 宿主协议：Environment 向宿主索取的最小信息
protocol DuoEnvironmentHost: AnyObject {
    var duoSize: CGSize { get }
    var duoSafeAreaInsets: UIEdgeInsets { get }
    var duoTraitCollection: UITraitCollection { get }
    /// 指定类型的 reserved regions（含 active 标记，由 Environment 自行筛选）
    func duoReservedRegions(_ kind: DuoReservedRegionKind) -> [DuoReservedRegion]
    /// 请求宿主重新布局
    func duoSetNeedsLayout()
}

// MARK: - DuoEnvironment（计算 / 发送 / 分发都在这）
final class DuoEnvironment {

    /// 触发刷新的来源
    enum RefreshReason {
        case layout, safeArea, trait, division, market, hinge
    }

    /// 宿主视图（用于读取几何与 reserved regions）
    weak var host: DuoEnvironmentHost?

    // MARK: 对外输出
    /// 最新状态；新订阅者会立刻收到当前值
    let statePublisher = CurrentValueSubject<DuoViewState, Never>(.empty)
    /// 当前状态快照
    private(set) var state: DuoViewState = .empty

    // MARK: 外部信号
    /// 是否已识别到 Duo 机型 / 市场（业务侧输入，与设备特性无关）
    var hasSeenDuoMarket: Bool = false {
        didSet {
            guard oldValue != hasSeenDuoMarket else { return }
            invalidate(.market)
        }
    }

    // MARK: 由 reservedRegions 得出的常量（updateConstants 维护，唯一来源）
    /// 当前折痕（UIKit 给出的最终折痕）；非空即代表存在 active 的 division 区域
    private(set) var fold: DuoFold?
    /// 当前遮挡
    private(set) var occlusion: DuoOcclusion = .none
    /// 是否存在 division 区域（含 inactive）—— 设备是否可折叠（Apple：用 inactive 区域做高层判断）
    private(set) var hasDivisionRegion: Bool = false

    /// 窗口是否处于分割（两屏）状态。
    /// 不单独存储：Apple 语义里「division 区域 active」就等于设备被折弯、内容应分成两块，
    /// 直接由折痕推导，避免出现第二个来源导致两边不一致。
    var windowHasDivision: Bool { fold != nil }

    /// 本次 layout pass 的来源
    private var pendingReason: RefreshReason = .layout

    /// 上一次铰链状态；只有状态真正变化（不是角度微动）才触发布局
    private var lastHingeStatus: UIHinge.Status?

    /// 是否已跑过首个 layout pass。reservedRegions 在此之前不可用（默认空），
    /// 用它区分「还没读到数」与「确认不是 Duo」，避免订阅者拿到歧义默认值。
    private var hasCompletedFirstLayout = false

    deinit {
        statePublisher.send(completion: .finished)
    }

    // MARK: - 监听入口（视图监听后统一调用）
    /// 记录来源并请求宿主重新布局；真正的读取与计算发生在 layout pass。
    func invalidate(_ reason: RefreshReason) {
        pendingReason = reason
        host?.duoSetNeedsLayout()
    }

    /// 铰链状态变化（视图的 UIHingeInteraction 回调转发进来）：状态变过才重新布局。
    func hingeStatusDidChange(_ status: UIHinge.Status?) {
        guard status != lastHingeStatus else { return }
        lastHingeStatus = status
        invalidate(.hinge)
    }

    // MARK: - 读取 reservedRegions，更新折痕 / 遮挡常量
    /// 让 UIKit 给出最终折痕与遮挡；有变化时请求重新布局。
    func updateConstants() {
        guard let host else { return }

        let divisions = host.duoReservedRegions(.division)
        // 折痕：只取当前 active 的 division，竖折 / 横折由区域形状判断
        let newFold = divisions.first(where: \.isActive).map { region in
            DuoFold(
                orientation: region.frame.height > region.frame.width ? .vertical : .horizontal,
                rect: region.frame
            )
        }
        // 存在 division 区域（含 inactive）→ 是可折叠设备
        let newHasDivision = !divisions.isEmpty
        // 遮挡：只取当前 active 的 occlusion
        let newOcclusion = DuoOcclusion(
            rects: host.duoReservedRegions(.occlusion).filter(\.isActive).map(\.frame)
        )

        guard newFold != fold
            || newOcclusion != occlusion
            || newHasDivision != hasDivisionRegion else { return }

        // 折痕出现 / 消失，即窗口分割状态变化（windowHasDivision 由 fold 推导）
        if newFold != fold {
            pendingReason = .division
        }

        fold = newFold
        occlusion = newOcclusion
        hasDivisionRegion = newHasDivision
        host.duoSetNeedsLayout()
    }

    // MARK: - 是不是 Duo
    /// 依据特性判断是不是 Duo：存在 division 区域，或已确认 Duo 市场；子类可重写。
    func isDuoDevice() -> Bool {
        hasDivisionRegion || hasSeenDuoMarket
    }

    // MARK: - 布局阶段：生成状态 -> 发送 -> 分发
    func refresh() {
        let reason = pendingReason
        pendingReason = .layout

        // 能从 layoutSubviews 走到这里，就说明首个 layout pass 已完成，reservedRegions 可信。
        hasCompletedFirstLayout = true

        let newState = buildState()
        // 状态未变化则不重复发送
        guard newState != state else { return }
        state = newState
        statePublisher.send(newState)
        dispatch(newState, reason: reason)
    }

    private func buildState() -> DuoViewState {
        guard let host else { return .empty }
        let isDuo = isDuoDevice()
        // fold 非空 ⇒ 存在 active 的 division ⇒ hasDivisionRegion 为真 ⇒ isDuo 必为真，
        // 所以这里 && isDuo 在逻辑上是冗余的；保留只为表达语义（是 Duo，且当前处于分屏）。
        let isActive = isDuo && windowHasDivision
        return DuoViewState(
            size: host.duoSize,
            safeAreaInsets: host.duoSafeAreaInsets,
            horizontalSizeClass: host.duoTraitCollection.horizontalSizeClass,
            verticalSizeClass: host.duoTraitCollection.verticalSizeClass,
            hingeOrientation: fold?.orientation ?? .none,
            fold: fold,
            occlusion: occlusion,
            isDuo: isDuo,
            isActive: isActive,
            isResolved: hasCompletedFirstLayout
        )
    }

    // MARK: - 分发处理
    private func dispatch(_ state: DuoViewState, reason: RefreshReason) {
        if state.isActive {
            handleDuo(state, reason: reason)
        } else {
            handleNonDuo(state, reason: reason)
        }
    }

    // MARK: - Duo 处理（折叠屏：按 state.fold / state.occlusion 规避折痕与遮挡）
    func handleDuo(_ state: DuoViewState, reason: RefreshReason) {
        // 默认无实现，子类可重写。
    }

    // MARK: - 非 Duo 处理（普通屏：直接使用整块区域）
    func handleNonDuo(_ state: DuoViewState, reason: RefreshReason) {
        // 默认无实现，子类可重写。
    }
}
