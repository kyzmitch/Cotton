//
//  HLSDownloadEngineMenuView.swift
//  catowser
//

import CoreBrowser
import CottonViewModels
import SwiftUI

typealias HLSDownloadEngineSettingsModel = BaseListViewModel<HLSDownloadEngine>

extension BaseListViewModel where EnumDataSourceType == HLSDownloadEngine {
    init(
        _ selected: EnumDataSourceType?,
        _ completion: @escaping PopClosure
    ) {
        self.init(
            NSLocalizedString("ttl_hls_download_method", comment: "HLS download method menu title"),
            completion,
            selected
        )
    }
}

struct HLSDownloadEngineMenuView: View {
    let viewModel: HLSDownloadEngineSettingsModel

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
                Text(LocalizedStringKey("txt_hls_download_method_footer"))
                    .font(.footnote)
            }
        }
        .navigationBarTitle(Text(verbatim: viewModel.viewTitle))
    }
}
