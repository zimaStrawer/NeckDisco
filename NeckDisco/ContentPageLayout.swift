import SwiftUI

enum ContentPageLayout {
    static let inset: CGFloat = 20
    static let sectionSpacing: CGFloat = 24
    // The title line is centered in a 44 pt row, so the visible gap is larger.
    static let sectionTitleSpacing: CGFloat = 4
    static let itemSpacing: CGFloat = 12
    static let bottomPadding: CGFloat = 28
    static let maxWidth: CGFloat = 768

    static func horizontalInset(for availableWidth: CGFloat) -> CGFloat {
        inset + max(0, (availableWidth - maxWidth) / 2)
    }
}

struct ContentSectionTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.title2.bold())
            .frame(minHeight: 44)
            .accessibilityAddTraits(.isHeader)
    }
}

struct ContentSection<Heading: View, Content: View>: View {
    @ViewBuilder var heading: () -> Heading
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: ContentPageLayout.sectionTitleSpacing) {
            heading()
            content()
        }
    }
}

extension ContentSection where Heading == ContentSectionTitle {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(heading: { ContentSectionTitle(title: title) }, content: content)
    }
}

struct ContentDetailTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.title.bold())
            .accessibilityAddTraits(.isHeader)
    }
}

struct ContentListSection<Content: View>: View {
    var title: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        Section(content: content, header: {
            if let title {
                ContentSectionTitle(title: title)
                    .foregroundStyle(Color.primary)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: ContentPageLayout.sectionTitleSpacing, trailing: 0))
            }
        })
        .listSectionMargins(.horizontal, ContentPageLayout.inset)
    }
}

extension View {
    @ViewBuilder
    func rootPageTitle(_ title: String, large: Bool = true) -> some View {
        let content = inlinePageTitle(title)
            .toolbar {
                if large {
                    ToolbarItem(placement: .title) {
                        Text(title)
                            .font(.largeTitle.bold())
                            .accessibilityAddTraits(.isHeader)
                    }
                }
            }
        if #available(iOS 27.2, *) {
            content.toolbarTitleAlignment(large ? .leading : .center)
        } else {
            content
        }
    }

    func inlinePageTitle(_ title: String) -> some View {
        navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
    }

    func contentColumn() -> some View {
        padding(.horizontal, ContentPageLayout.inset)
            .frame(maxWidth: ContentPageLayout.maxWidth)
            .frame(maxWidth: .infinity)
    }

    func contentScrollPadding() -> some View {
        padding(.top, ContentPageLayout.itemSpacing)
            .padding(.bottom, ContentPageLayout.bottomPadding)
    }

    func contentBottomBar() -> some View {
        padding(.vertical, 8)
            .contentColumn()
    }

    func contentListLayout() -> some View {
        listSectionSpacing(ContentPageLayout.sectionSpacing)
            .environment(\.defaultMinListHeaderHeight, 0)
            .frame(maxWidth: ContentPageLayout.maxWidth)
            .frame(maxWidth: .infinity)
    }
}
