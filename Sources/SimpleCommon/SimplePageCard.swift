import SwiftUI

/// Default launcher card content. Supply any icon, title, and supplementary views;
/// the enclosing grid supplies the card background, corner radius, and editing interaction.
public struct SimplePageCard<Icon: View, Title: View, Supplement: View>: View {
    private let icon: Icon
    private let title: Title
    private let supplement: Supplement

    public init(@ViewBuilder icon: () -> Icon, @ViewBuilder title: () -> Title,
                @ViewBuilder supplement: () -> Supplement) {
        self.icon = icon(); self.title = title(); self.supplement = supplement()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            icon.font(.largeTitle).foregroundStyle(.tint)
            title.font(.headline).foregroundStyle(.primary)
            supplement.font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SimplePageCard where Supplement == EmptyView {
    public init(@ViewBuilder icon: () -> Icon, @ViewBuilder title: () -> Title) {
        self.init(icon: icon, title: title, supplement: { EmptyView() })
    }
}

extension SimplePageCard where Icon == Image, Title == Text, Supplement == EmptyView {
    public init(_ title: LocalizedStringKey, systemImage: String) {
        self.init(icon: { Image(systemName: systemImage) }, title: { Text(title) })
    }

    public init(title: Text, image: Image) {
        self.init(icon: { image }, title: { title })
    }
}

#if canImport(UIKit) && !os(tvOS) && !os(watchOS)
import UIKit

/// Native UIKit card content with multiline Dynamic Type text. Install as a cell's
/// `contentConfiguration`, or provide your own UIContentConfiguration/custom views.
public struct SimplePageCardContentConfiguration: UIContentConfiguration {
    public var title: String
    public var subtitle: String?
    public var image: UIImage?
    public var tintColor: UIColor = .tintColor

    public init(title: String, image: UIImage? = nil, subtitle: String? = nil) {
        self.title = title; self.image = image; self.subtitle = subtitle
    }

    public func makeContentView() -> UIView & UIContentView { SimplePageCardContentView(configuration: self) }
    public func updated(for state: UIConfigurationState) -> Self { self }
}

@MainActor private final class SimplePageCardContentView: UIView, UIContentView {
    var configuration: UIContentConfiguration { didSet { update() } }
    private let imageView = UIImageView()
    private let title = UILabel()
    private let subtitle = UILabel()

    init(configuration: SimplePageCardContentConfiguration) {
        self.configuration = configuration
        super.init(frame: .zero)
        imageView.contentMode = .scaleAspectFit
        imageView.setContentHuggingPriority(.required, for: .vertical)
        title.font = .preferredFont(forTextStyle: .headline)
        subtitle.font = .preferredFont(forTextStyle: .subheadline)
        subtitle.textColor = .secondaryLabel
        title.numberOfLines = 0; subtitle.numberOfLines = 0
        title.adjustsFontForContentSizeCategory = true; subtitle.adjustsFontForContentSizeCategory = true
        let stack = UIStackView(arrangedSubviews: [imageView, title, subtitle])
        stack.axis = .vertical; stack.alignment = .leading; stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalToConstant: 32), imageView.heightAnchor.constraint(equalToConstant: 32),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
        update()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    private func update() {
        guard let configuration = configuration as? SimplePageCardContentConfiguration else { return }
        imageView.image = configuration.image
        imageView.tintColor = configuration.tintColor
        imageView.isHidden = configuration.image == nil
        title.text = configuration.title
        subtitle.text = configuration.subtitle
        subtitle.isHidden = configuration.subtitle == nil
    }
}
#endif
