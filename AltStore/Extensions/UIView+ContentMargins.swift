//
//  UIView+ContentMargins.swift
//  AltStore
//

@preconcurrency import UIKit

extension UIView
{
    static let maxContentMargin: CGFloat = 20
    
    static func contentMargins(from reference: UIView) -> (left: CGFloat, right: CGFloat)
    {
        let safe = reference.safeAreaInsets
        let left = safe.left + min(max(reference.layoutMargins.left - safe.left, 0), maxContentMargin)
        let right = safe.right + min(max(reference.layoutMargins.right - safe.right, 0), maxContentMargin)
        return (left, right)
    }
    
    func applyHorizontalMargins(from reference: UIView)
    {
        self.insetsLayoutMarginsFromSafeArea = false
        self.preservesSuperviewLayoutMargins = false
        let margins = Self.contentMargins(from: reference)
        self.layoutMargins.left = margins.left
        self.layoutMargins.right = margins.right
        
        if let cell = self as? UICollectionViewCell
        {
            cell.contentView.insetsLayoutMarginsFromSafeArea = false
        }
    }
}

extension UICollectionView
{
    var availableItemWidth: CGFloat {
        max(self.bounds.width - self.adjustedContentInset.left - self.adjustedContentInset.right, 1)
    }
}

extension UIViewController
{
    func applyPhoneTitleMargin()
    {
        #if os(iOS)
        guard UIDevice.current.userInterfaceIdiom == .phone, let navigationBar = self.navigationController?.navigationBar else { return }
        if navigationBar.layoutMargins.left != 20 { navigationBar.layoutMargins.left = 20 }
        #endif
    }
}
