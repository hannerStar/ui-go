import UIKit
import Combine

/// Duo 上提供系统返回：nav bar 显示 / 隐藏随状态切换。
/// 非 Duo：隐藏系统 nav bar，用自定义 HeaderView 的返回按钮。
final class DuoNavController: UINavigationController {

    private var cancellable: AnyCancellable?

    init(rootViewController: UIViewController, environment: DuoEnvironment) {
        super.init(rootViewController: rootViewController)
        cancellable = environment.statePublisher
            .sink { [weak self] state in self?.apply(state) }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func apply(_ state: DuoViewState) {
        setNavigationBarHidden(!state.isDuo, animated: false)
    }
}

/// 业务 VC 基类：持有自定义 HeaderView。
/// Duo 上隐藏其返回按钮（让位给系统返回），非 Duo 用自定义返回。
class DuoContentViewController: UIViewController {

    let headerView = DemoHeaderView()
    private var cancellable: AnyCancellable?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.addSubview(headerView)
        headerView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            headerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            headerView.heightAnchor.constraint(equalToConstant: 44),
        ])
        headerView.onBack = { [weak self] in
            self?.navigationController?.popViewController(animated: true)   // 占位：换成你真实返回逻辑
        }
    }

    /// 接入环境后：Duo 上用系统返回，隐藏自定义 header 返回按钮。
    func bindDuo(_ environment: DuoEnvironment) {
        cancellable = environment.statePublisher
            .sink { [weak self] state in
                self?.headerView.showsBackButton = !state.isDuo
            }
    }
}
