import SwiftUI

struct AudioDetailView: View {
    let track: DailyAudio
    let previewStep: (Int) -> Void

    @State private var showsDescription = false
    @Environment(\.dynamicTypeSize) private var textSize

    private var theme: AudioTheme { .forTrack(track) }

    var body: some View {
        GeometryReader { geometry in
            let contentInset = ContentPageLayout.horizontalInset(for: geometry.size.width)
            detailScroll(contentInset: contentInset)
        }
        .foregroundStyle(.white)
        .background(theme.pageBackground)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(
                    item: "\(track.rawValue) · NeckDisco",
                    subject: Text(track.rawValue),
                    message: Text(track.summary)
                )
            }
        }
        .sheet(isPresented: $showsDescription) {
            AudioDescriptionSheet(track: track)
                .presentationDetents([.large])
        }
    }

    private func detailScroll(contentInset: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ContentPageLayout.sectionSpacing) {
                header
                    .frame(maxWidth: .infinity)
                steps.padding(.horizontal, contentInset)
                feedback.padding(.horizontal, contentInset)
                recommendations(contentInset: contentInset)
                musicCredit.padding(.horizontal, contentInset)
            }
            .padding(.bottom, ContentPageLayout.bottomPadding)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectHidden(true, for: .bottom)
    }

    private var header: some View {
        VStack(spacing: ContentPageLayout.itemSpacing) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { HomeArtwork(name: track.artwork) }
                .clipShape(.rect(cornerRadius: 18))
                .frame(maxWidth: 350)
                .accessibilityHidden(true)

            VStack(spacing: 5) {
                ContentDetailTitle(title: track.rawValue)
                Text(track.caption)
                    .font(.subheadline)
                    .foregroundStyle(secondaryText)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: ContentPageLayout.itemSpacing) {
                    fact(track.scenario, label: "场景")
                    Divider().overlay(dividerColor)
                    fact(trainingTime, label: "时长")
                    Divider().overlay(dividerColor)
                    fact("入门", label: "难度")
                }
                .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: ContentPageLayout.itemSpacing) {
                    fact(track.scenario, label: "场景")
                    fact(trainingTime, label: "时长")
                    fact("入门", label: "难度")
                }
            }
            .frame(maxWidth: 480)

            descriptionPreview
        }
        .multilineTextAlignment(.center)
        .padding(.top, ContentPageLayout.itemSpacing)
        .contentColumn()
    }

    @ViewBuilder
    private var descriptionPreview: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                descriptionExcerpt
                moreButton
            }
        } else {
            descriptionExcerpt
                .mask { descriptionFade }
                .overlay(alignment: Alignment(horizontal: .trailing, vertical: .lastTextBaseline)) {
                    moreButton
                }
        }
    }

    private var descriptionExcerpt: some View {
        Text(([track.summary] + track.descriptionParagraphs).joined(separator: " "))
            .font(.body)
            .foregroundStyle(secondaryText)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            .accessibilityLabel(track.summary)
    }

    private var descriptionFade: some View {
        VStack(spacing: 0) {
            Rectangle()
            // Measure a body-text line so only the final line is faded.
            Text("简")
                .font(.body)
                .hidden()
                .frame(maxWidth: .infinity)
                .overlay {
                    HStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 26)
                        moreLabel.padding(.leading, 8).hidden()
                    }
                }
        }
    }

    private var moreLabel: some View {
        Text("更多")
            .font(.subheadline.weight(.semibold))
            .fixedSize(horizontal: true, vertical: false)
    }

    private var moreButton: some View {
        Button {
            showsDescription = true
        } label: {
            moreLabel
                .foregroundStyle(.white)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("更多曲目介绍")
    }

    private func fact(_ value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.headline)
                .fixedSize(horizontal: true, vertical: true)
            Text(label)
                .font(.footnote)
                .foregroundStyle(secondaryText)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    private var trainingTime: String {
        Duration.seconds(Int(track.clipDuration)).formatted(.time(pattern: .minuteSecond))
    }

    private var musicCredit: some View {
        let recording = track.musicRecording
        return ContentSection("曲目来源") {
            VStack(alignment: .leading, spacing: 4) {
                if let source = URL(string: "https://incompetech.com/music/royalty-free/index.html?isrc=\(recording.isrc)") {
                    Link("\(recording.title) · \(DailyAudio.recordingArtist)", destination: source)
                }
                if let license = URL(string: "https://creativecommons.org/licenses/by/4.0/") {
                    Link("CC BY 4.0", destination: license)
                }
                Text("已混缩为单声道并调整电平。")
                    .foregroundStyle(secondaryText)
            }
            .font(.footnote)
        }
    }

    private var steps: some View {
        let duration = track.clipDuration

        return ContentSection("步骤说明") {
            stepRows(duration: duration, time: trainingTime)
        }
    }

    private func stepRows(duration: TimeInterval, time: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(SessionPath.targets.indices, id: \.self) { index in
                let direction = SessionPath.targets[index].direction
                if index > 0 {
                    Divider()
                        .overlay(dividerColor)
                        .padding(.leading, 48)
                }
                HStack(spacing: 12) {
                    HStack(spacing: 12) {
                        Text(index + 1, format: .number)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(secondaryText)
                            .frame(minWidth: 20, alignment: .leading)
                        Text(direction.instruction)
                            .font(.body)
                            .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(duration > 0 ? time : "—")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(secondaryText)
                            .fixedSize()
                    }
                    .accessibilityElement(children: .combine)

                    Button {
                        previewStep(index)
                    } label: {
                        Label("试听\(direction.rawValue)方声源", systemImage: "play.fill")
                            .labelStyle(.iconOnly)
                            .font(.subheadline)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .tint(.white)
                    .disabled(duration <= 0)
                }
                .padding(.leading, 16)
                .padding(.trailing, 4)
                .padding(.vertical, 2)
            }
        }
        .background(theme.panel, in: .rect(cornerRadius: 16))
    }

    private var feedback: some View {
        ContentSection("用户反馈") {
            Label("暂无用户反馈", systemImage: "bubble.left")
                .font(.subheadline)
                .foregroundStyle(secondaryText)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.panel, in: .rect(cornerRadius: 16))
        }
    }

    private func recommendations(contentInset: CGFloat) -> some View {
        ContentSection {
            ContentSectionTitle(title: "其他推荐")
                .padding(.horizontal, contentInset)
        } content: {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: ContentPageLayout.itemSpacing) {
                    ForEach(track.relatedTracks) { item in
                        NavigationLink(value: AppRoute.audio(item)) {
                            VStack(alignment: .leading, spacing: 6) {
                                HomeArtwork(name: item.artwork)
                                    .frame(width: 126, height: 126)
                                    .clipShape(.rect(cornerRadius: 10))
                                Text(item.rawValue)
                                    .font(.subheadline.weight(.semibold))
                                Text(item.caption)
                                    .font(.footnote)
                                    .foregroundStyle(secondaryText)
                            }
                            .frame(width: textSize.isAccessibilitySize ? 190 : 126, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, contentInset, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
    }

    private var secondaryText: Color { .white.opacity(0.82) }
    private var dividerColor: Color { .white.opacity(0.12) }
}

private struct AudioDescriptionSheet: View {
    let track: DailyAudio
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ContentPageLayout.itemSpacing) {
                    Text(track.summary)
                    ForEach(track.descriptionParagraphs, id: \.self) { paragraph in
                        Text(paragraph)
                    }
                    Text(track.preparation)
                }
                .font(.body)
                .contentScrollPadding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentColumn()
            }
            .inlinePageTitle(track.rawValue)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }
}
