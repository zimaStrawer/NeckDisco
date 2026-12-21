import SwiftUI

struct TrainingHome: View {
    enum Page { case home, search, shelf(HomeShelf) }

    var page: Page = .home
    @Binding var savedFavorites: SavedFavorites

    @State private var query = ""
    @Environment(\.dynamicTypeSize) private var textSize

    private let inset = ContentPageLayout.inset
    private let cardSpacing = ContentPageLayout.itemSpacing

    var body: some View {
        switch page {
        case .home: home
        case .search: searchResults
        case .shelf(let shelf): shelfPage(shelf)
        }
    }

    private var home: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width, ContentPageLayout.maxWidth)
            ScrollView {
                VStack(alignment: .leading, spacing: ContentPageLayout.sectionSpacing) {
                    featured(width: width)
                    ContentSection {
                        shelfHeading(.scenes)
                    } content: {
                        audioCards(DailyAudio.scenes, cardWidth: tileWidth(for: width))
                    }
                    tiles(.plans, width: width, imageRatio: 16.0 / 9)
                    articles(width: width)
                }
                .contentScrollPadding()
                .frame(width: width)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func featured(width: CGFloat) -> some View {
        let cardWidth = textSize.isAccessibilitySize
            ? min(width - 2 * inset, 360)
            : min(width * 0.62, 320)

        return ContentSection {
            ContentSectionTitle(title: DailyAudio.shelfTitle)
                .padding(.horizontal, inset)
        } content: {
            audioCards(DailyAudio.featured, cardWidth: cardWidth)
        }
    }

    private func audioCards(_ tracks: [DailyAudio], cardWidth: CGFloat) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: cardSpacing) {
                ForEach(tracks) { audio in
                    NavigationLink(value: AppRoute.audio(audio)) {
                        audioCard(audio, width: cardWidth)
                    }
                    .buttonStyle(.plain)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, inset, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
    }

    private func audioCard(_ audio: DailyAudio, width: CGFloat) -> some View {
        let summary = Text(audio.summary)
            .font(.subheadline)
            .foregroundStyle(.secondary)

        return VStack(alignment: .leading, spacing: 10) {
            HomeArtwork(name: audio.artwork)
                .frame(width: width, height: width)

            VStack(alignment: .leading, spacing: 6) {
                Text(audio.rawValue)
                    .font(.headline)
                if textSize.isAccessibilitySize {
                    summary
                } else {
                    summary.lineLimit(2, reservesSpace: true)
                }
            }
            .padding([.horizontal, .bottom], 16)
        }
        .frame(width: width, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(.rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    private func tileWidth(for width: CGFloat) -> CGFloat {
        textSize.isAccessibilitySize ? min(width - 2 * inset, 360) : min((width - 70) / 2, 226)
    }

    private func tiles(_ shelf: HomeShelf, width: CGFloat, imageRatio: CGFloat) -> some View {
        let cardWidth = tileWidth(for: width)

        return ContentSection {
            shelfHeading(shelf)
        } content: {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: cardSpacing) {
                    ForEach(shelf.entries) { entry in
                        entryLink(entry) {
                            VStack(alignment: .leading, spacing: 4) {
                                HomeArtwork(name: entry.artwork)
                                    .frame(width: cardWidth, height: cardWidth / imageRatio)
                                    .clipShape(.rect(cornerRadius: 11))
                                    .padding(.bottom, 4)
                                Text(entry.title)
                                    .font(.subheadline.weight(.semibold))
                                Text(entry.caption)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: cardWidth, alignment: .leading)
                            .contentShape(.rect)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, inset, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
    }

    private func articles(width: CGFloat) -> some View {
        let entries = HomeShelf.articles.entries
        let rowsPerColumn = 3
        let cardWidth = tileWidth(for: width)
        let columnWidth = textSize.isAccessibilitySize ? cardWidth : 2 * cardWidth + cardSpacing
        let trailingInset = max(inset, width - inset - columnWidth)

        return ContentSection {
            shelfHeading(.articles)
        } content: {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: cardSpacing) {
                    ForEach(Array(stride(from: 0, to: entries.count, by: rowsPerColumn)), id: \.self) { start in
                        let end = min(start + rowsPerColumn, entries.count)
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(entries[start..<end]) { entry in
                                articleRow(entry)
                                if entry.id != entries[end - 1].id {
                                    Divider()
                                        .padding(.vertical, 7)
                                        .padding(.leading, 60)
                                        .padding(.trailing, inset - cardSpacing)
                                }
                            }
                        }
                        .frame(width: columnWidth)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(
                .horizontal,
                EdgeInsets(top: 0, leading: inset, bottom: 0, trailing: trailingInset),
                for: .scrollContent
            )
            .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
            .scrollIndicators(.hidden)
        }
    }

    private func articleRow(_ entry: HomeEntry) -> some View {
        HStack(spacing: 0) {
            entryLink(entry) {
                entryRow(entry, titleLineLimit: textSize.isAccessibilitySize ? nil : 1, verticalPadding: 0)
            }
            Menu {
                ShareLink(item: entry.shareText, subject: Text(entry.title)) {
                    Label("分享", systemImage: "square.and.arrow.up")
                }
                let isFavorite = savedFavorites.contains(entry)
                Button(
                    isFavorite ? "取消收藏" : "收藏",
                    systemImage: isFavorite ? "star.slash" : "star"
                ) {
                    savedFavorites.toggle(entry)
                }
            } label: {
                Label("更多", systemImage: "ellipsis")
                    .labelStyle(.iconOnly)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .accessibilityLabel("更多，\(entry.title)")
        }
    }

    private func shelfHeading(_ shelf: HomeShelf) -> some View {
        NavigationLink(value: AppRoute.shelf(shelf)) {
            HStack(spacing: 7) {
                ContentSectionTitle(title: shelf.rawValue)
                Image(systemName: "chevron.forward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("查看全部")
        .padding(.horizontal, inset)
    }

    private func entryLink<Label: View>(_ entry: HomeEntry, @ViewBuilder label: () -> Label) -> some View {
        NavigationLink(value: entry.audio.map(AppRoute.audio) ?? .item(entry), label: label)
            .buttonStyle(.plain)
    }

    private func entryRow(_ entry: HomeEntry, titleLineLimit: Int? = nil, verticalPadding: CGFloat = 7) -> some View {
        HStack(spacing: 12) {
            HomeArtwork(name: entry.artwork)
                .frame(width: 48, height: 48)
                .clipShape(.rect(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(titleLineLimit)
                Text(entry.summary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 1)
            }
            Spacer(minLength: 4)
        }
        .padding(.vertical, verticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private var searchResults: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let tracks = DailyAudio.featured.filter {
            term.isEmpty || "\($0.rawValue) \($0.caption)".localizedStandardContains(term)
        }
        let shelves = HomeShelf.allCases.map { shelf in
            (shelf, shelf.entries.filter { term.isEmpty || $0.matches(term) })
        }

        return List {
            if !tracks.isEmpty {
                ContentListSection(title: DailyAudio.shelfTitle) {
                    ForEach(tracks) { audio in
                        NavigationLink(value: AppRoute.audio(audio)) {
                            Text(audio.rawValue)
                        }
                    }
                }
            }
            ForEach(shelves, id: \.0) { shelf, matches in
                if !matches.isEmpty {
                    ContentListSection(title: shelf.rawValue) {
                        ForEach(matches) { entry in
                            entryLink(entry) { entryRow(entry) }
                        }
                    }
                }
            }
        }
        .overlay {
            if tracks.isEmpty && shelves.allSatisfy({ $0.1.isEmpty }) {
                ContentUnavailableView.search(text: term)
            }
        }
        .listStyle(.insetGrouped)
        .contentListLayout()
        .inlinePageTitle("搜索")
        .toolbarVisibility(.visible, for: .navigationBar)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索音频、场景、计划或文章")
    }

    private func shelfPage(_ shelf: HomeShelf) -> some View {
        List {
            ContentListSection {
                ForEach(shelf.entries) { entry in
                    entryLink(entry) { entryRow(entry) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentListLayout()
        .inlinePageTitle(shelf.rawValue)
        .toolbarVisibility(.visible, for: .navigationBar)
    }
}

struct HomeEntryDetail: View {
    let entry: HomeEntry
    let openPractice: () -> Void

    private let mint = Color(red: 0.71, green: 0.95, blue: 0.85)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ContentPageLayout.itemSpacing) {
                HomeArtwork(name: entry.detailArtwork ?? entry.artwork)
                    .frame(height: 188)
                    .clipShape(.rect(cornerRadius: 14))
                Text(entry.caption)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(mint)
                ContentDetailTitle(title: entry.title)
                Text(entry.summary)
                    .font(.headline)
                ForEach(entry.paragraphs, id: \.self) { paragraph in
                    Text(paragraph)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                if let source = entry.source, let url = source.url {
                    Link(destination: url) {
                        Label(source.title, systemImage: "arrow.up.right.square")
                            .font(.subheadline)
                    }
                }
                if entry.linksToPractice {
                    Button("进入四向寻声练习", systemImage: "play.fill", action: openPractice)
                        .buttonStyle(.glassProminent)
                }
            }
            .contentScrollPadding()
            .contentColumn()
        }
        .inlinePageTitle(entry.title)
        .toolbarVisibility(.visible, for: .navigationBar)
    }
}

struct HomeArtwork: View {
    let name: String

    static func image(named name: String) -> UIImage? { UIImage(named: name) }

    var body: some View {
        GeometryReader { geometry in
            if let image = Self.image(named: name) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
            } else {
                Color(uiColor: .secondarySystemBackground)
            }
        }
        .accessibilityHidden(true)
    }
}
