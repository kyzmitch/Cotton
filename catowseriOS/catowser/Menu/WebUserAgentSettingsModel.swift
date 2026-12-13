//
//  WebUserAgentSettingsModel.swift
//  catowser
//

import CoreBrowser
import CottonViewModels
import Foundation
import SwiftUI

typealias WebUserAgentSettingsModel = BaseListViewModel<WebUserAgent>

extension BaseListViewModel where EnumDataSourceType == WebUserAgent {
    init(
        _ selected: EnumDataSourceType?,
        _ completion: @escaping PopClosure
    ) {
        self.init(
            NSLocalizedString("ttl_user_agent_menu", comment: ""),
            completion,
            selected
        )
    }
}

extension WebUserAgent: CustomStringConvertible {
    public var description: String {
        switch self {
        case .safariThisDevice:
            return NSLocalizedString("txt_user_agent_safari_device", comment: "")
        case .webKitDefault:
            return NSLocalizedString("txt_user_agent_webkit_default", comment: "")
        case .safariDesktopSites:
            return NSLocalizedString("txt_user_agent_safari_desktop", comment: "")
        case .chromeAndroid:
            return NSLocalizedString("txt_user_agent_chrome_android", comment: "")
        case .chromeWindows:
            return NSLocalizedString("txt_user_agent_chrome_windows", comment: "")
        case .edgeWindows:
            return NSLocalizedString("txt_user_agent_edge_windows", comment: "")
        case .firefoxWindows:
            return NSLocalizedString("txt_user_agent_firefox_windows", comment: "")
        @unknown default:
            fatalError("Unhandled WebUserAgent case")
        }
    }
}

extension WebUserAgent: Identifiable {
    public var id: RawValue {
        rawValue
    }

    public typealias ID = RawValue
}

struct WebUserAgentMenuView: View {
    let viewModel: WebUserAgentSettingsModel

    var body: some View {
        List {
            Section {
                ForEach(viewModel.dataSource) { option in
                    if option == viewModel.selected {
                        Text(option.description)
                            .font(Font.headline)
                            .onTapGesture {
                                viewModel.onPop(option)
                            }
                    } else {
                        Text(option.description)
                            .onTapGesture {
                                viewModel.onPop(option)
                            }
                    }
                }
            } footer: {
                Text(LocalizedStringKey("txt_user_agent_compat_note"))
                    .font(.footnote)
            }
        }
        .navigationBarTitle(Text(verbatim: viewModel.viewTitle))
    }
}