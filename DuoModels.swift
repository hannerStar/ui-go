//
//  DuoModels.swift
//  swift duo
//
//  Duo 适配的数据模型与布局度量（纯数据 + 纯计算，不依赖任何视图）。
//  分层：Models（本文件） / Environment / MonitorView。
//

import UIKit

// MARK: - 竖栏（铰链）方向
enum DuoHingeOrientation: Equatable {
    case none
    /// 竖折（book 姿态）：两屏左右排布，折痕是一条竖线
    case vertical
    /// 横折（tabletop 姿态）：两屏上下排布，折痕是一条横线
    case horizontal
}

// MARK: - 折痕
struct DuoFold: Equatable {
    let orientation: DuoHingeOrientation
    /// 折痕带状区域（宿主视图坐标系）
    let rect: CGRect
}

// MARK: - 遮挡
struct DuoOcclusion: Equatable {
    /// 被铰链 / 相机等遮挡的区域（宿主视图坐标系）
    let rects: [CGRect]

    static let none = DuoOcclusion(rects: [])

    var isEmpty: Bool { rects.isEmpty }
}

// MARK: - 对外发送的状态
struct DuoViewState: Equatable {
    /// 宿主尺寸
    let size: CGSize
    /// 安全区域
    let safeAreaInsets: UIEdgeInsets
    /// 尺寸类别
    let horizontalSizeClass: UIUserInterfaceSizeClass
    let verticalSizeClass: UIUserInterfaceSizeClass
    /// 竖栏方向
    let hingeOrientation: DuoHingeOrientation
    /// 折痕
    let fold: DuoFold?
    /// 遮挡
    let occlusion: DuoOcclusion
    /// 是不是 Duo
    let isDuo: Bool
    /// isDuo && windowHasDivision
    let isActive: Bool
    /// 是否已跑过首个 layout pass。
    /// 订阅者可能先收到 `.empty`（isResolved == false），那是「还没读到数」而不是
    /// 「确认不是 Duo」，应跳过；isResolved == true 之后的 isDuo / isActive 才是结论。
    let isResolved: Bool

    static let empty = DuoViewState(
        size: .zero,
        safeAreaInsets: .zero,
        horizontalSizeClass: .unspecified,
        verticalSizeClass: .unspecified,
        hingeOrientation: .none,
        fold: nil,
        occlusion: .none,
        isDuo: false,
        isActive: false,
        isResolved: false
    )
}

// MARK: - 布局度量（「该补多少安全区」的唯一来源）
/// 谁要施加 additionalSafeAreaInsets，都从这里取：BaseNav、以及 present 出来的顶层 VC。
///
/// 用法（顶层 VC 才负责，parent 非空说明已有人管，天然避免重复施加）：
///     environment.statePublisher
///         .sink { [weak self] state in
///             guard let self, self.parent == nil else { return }
///             self.additionalSafeAreaInsets = DuoLayoutMetrics.additionalSafeAreaInsets(for: state)
///         }
enum DuoLayoutMetrics {

    /// 展开横屏时「内容不拉伸」需要补的安全区增量：内容保持 1:1（边长取短边），居中，
    /// 两侧各留出多出来的一半宽度作为背景。
    ///
    /// 幂等：只读 state.size，绝不回读 safeAreaInsets —— 宿主 view 的 safeAreaInsets 里
    /// 已经含了上一次施加的 additionalSafeAreaInsets，回读会一轮比一轮大；覆盖式赋值天然收敛。
    /// 非 active（未解析 / 非 Duo / 未分屏）返回 .zero，调用方直接覆盖即可复位。
    static func additionalSafeAreaInsets(for state: DuoViewState) -> UIEdgeInsets {
        guard state.isResolved, state.isActive else { return .zero }
        // 只有横屏需要留白；竖屏内容直接用满。
        guard state.size.width > state.size.height else { return .zero }
        let side = max(0, (state.size.width - state.size.height) / 2)
        return UIEdgeInsets(top: 0, left: side, bottom: 0, right: side)
    }
}

// MARK: - reserved region 的抽象（隔离 UIKit 具体拼写）
enum DuoReservedRegionKind {
    case division   // 折痕 / 分屏
    case occlusion  // 相机 / 灵动岛等遮挡
}

/// 与 UIKit 解耦的区域描述
struct DuoReservedRegion: Equatable {
    let frame: CGRect
    let isActive: Bool
}
