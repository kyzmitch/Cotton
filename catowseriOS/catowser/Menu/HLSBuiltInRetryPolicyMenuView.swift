//
//  HLSBuiltInRetryPolicyMenuView.swift
//  catowser
//

import CoreBrowser
import CottonViewModels
import SwiftUI

typealias HLSBuiltInRetryPolicySettingsModel = BaseListViewModel<HLSBuiltInRetryPolicy>

extension BaseListViewModel where EnumDataSourceType == HLSBuiltInRetryPolicy {
    init(
        _ selected: EnumDataSourceType?,
        _ completion: @escaping PopClosure
    ) {
        self.init(
            NSLocalizedString("ttl_hls_builtin_retry", comment: "Built-in HLS retry policy menu title"),
            completion,
            selected
        )
    }
}

struct HLSBuiltInRetryPolicyMenuView: View {
    let viewModel: HLSBuiltInRetryPolicySettingsModel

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
                Text(LocalizedStringKey("txt_hls_builtin_retry_footer"))
                    .font(.footnote)
            }
        }
        .navigationBarTitle(Text(verbatim: viewModel.viewTitle))
    }
}
