//
//  VideoQualityPreferenceMenuView.swift
//  catowser
//

import CoreBrowser
import CottonViewModels
import SwiftUI

typealias VideoQualityPreferenceSettingsModel = BaseListViewModel<VideoQualityPreference>

extension BaseListViewModel where EnumDataSourceType == VideoQualityPreference {
    init(
        _ selected: EnumDataSourceType?,
        _ completion: @escaping PopClosure
    ) {
        self.init(
            NSLocalizedString("ttl_video_quality_menu", comment: "Default video quality menu title"),
            completion,
            selected
        )
    }
}

struct VideoQualityPreferenceMenuView: View {
    let viewModel: VideoQualityPreferenceSettingsModel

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
                Text(LocalizedStringKey("txt_video_quality_menu_footer"))
                    .font(.footnote)
            }
        }
        .navigationBarTitle(Text(verbatim: viewModel.viewTitle))
    }
}