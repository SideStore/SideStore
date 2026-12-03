//
//  NewsCollectionViewCell.swift
//  AltStore
//
//  Created by Riley Testut on 8/29/19.
//  Copyright © 2019 Riley Testut. All rights reserved.
//

@preconcurrency import UIKit

#if os(iOS)
final class NewsCollectionViewCell: UICollectionViewCell {
    let titleLabel = UILabel()
    let captionLabel = UILabel()
    let imageView = UIImageView()
    // Source colors are an accent, never a background behind text.
    let contentBackgroundView = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)

        let surface = UIView()
        surface.backgroundColor = .secondarySystemGroupedBackground
        surface.layer.cornerCurve = .continuous
        surface.layer.cornerRadius = 20
        surface.clipsToBounds = true
        surface.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(surface)

        let labels = UIStackView(arrangedSubviews: [titleLabel, captionLabel])
        labels.axis = .vertical
        labels.spacing = 6
        titleLabel.font = .preferredFont(forTextStyle: .title3)
        titleLabel.textColor = .label
        captionLabel.font = .preferredFont(forTextStyle: .subheadline)
        captionLabel.textColor = .secondaryLabel
        for label in [titleLabel, captionLabel] {
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
        }

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.isAccessibilityElement = false
        let imageHeight = imageView.heightAnchor.constraint(equalTo: imageView.widthAnchor, multiplier: 9.0 / 16.0)
        imageHeight.priority = .defaultHigh
        imageHeight.isActive = true
        imageView.isHidden = true

        let layout = UIStackView(arrangedSubviews: [imageView, labels])
        layout.axis = .vertical
        layout.spacing = 14
        layout.isLayoutMarginsRelativeArrangement = true
        layout.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 17, trailing: 16)
        layout.translatesAutoresizingMaskIntoConstraints = false
        surface.addSubview(layout)

        contentBackgroundView.backgroundColor = ReStoreBrand.cobalt
        contentBackgroundView.translatesAutoresizingMaskIntoConstraints = false
        surface.addSubview(contentBackgroundView)

        NSLayoutConstraint.activate([
            surface.topAnchor.constraint(equalTo: contentView.topAnchor),
            surface.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            surface.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            layout.topAnchor.constraint(equalTo: surface.topAnchor),
            layout.bottomAnchor.constraint(equalTo: surface.bottomAnchor),
            layout.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            layout.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            contentBackgroundView.widthAnchor.constraint(equalToConstant: 3),
            contentBackgroundView.topAnchor.constraint(equalTo: surface.topAnchor),
            contentBackgroundView.bottomAnchor.constraint(equalTo: surface.bottomAnchor),
            contentBackgroundView.leadingAnchor.constraint(equalTo: surface.leadingAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("Use the programmatic News cell") }
}
#else
final class NewsCollectionViewCell: UICollectionViewCell
{
    @IBOutlet var titleLabel: UILabel!
    @IBOutlet var captionLabel: UILabel!
    @IBOutlet var imageView: UIImageView!
    @IBOutlet var contentBackgroundView: UIView!
    
    override func awakeFromNib()
    {
        super.awakeFromNib()
        
        let descriptor = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .title2).bolded()
        self.titleLabel.font = UIFont(descriptor: descriptor, size: 0.0)
        
        self.contentView.preservesSuperviewLayoutMargins = true
        
        self.contentBackgroundView.layer.cornerRadius = 30
        self.contentBackgroundView.clipsToBounds = true
        
        self.imageView.layer.cornerRadius = 30
        self.imageView.clipsToBounds = true
    }
}
#endif
