//
//  UIView+PositionSnapshot.swift
//  AltStore
//

@preconcurrency import UIKit

@MainActor
struct ViewPositionSnapshot
{
    private struct Entry
    {
        let view: UIView
        let position: CGPoint
        let bounds: CGRect
        let transform: CATransform3D
    }
    
    static var isSuspended = true
    
    private var entries = [Entry]()
    
    init(roots: [UIView])
    {
        for root in roots
        {
            self.collect(root)
        }
    }
    
    private mutating func collect(_ view: UIView)
    {
        self.entries.append(Entry(view: view, position: view.layer.position, bounds: view.layer.bounds, transform: view.layer.transform))
        
        for subview in view.subviews
        {
            self.collect(subview)
        }
    }
    
    func animateToCurrent(label: String, duration: TimeInterval = 0.4, additive: Bool = false)
    {
        guard !Self.isSuspended else
        {
            debugLog("[SidebarAnimation] \(label): skipped (launch restore)")
            return
        }
        
        let timing = CAMediaTimingFunction(name: .easeInEaseOut)
        var animated = 0
        var largest: CGFloat = 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        
        for entry in self.entries where entry.view.window != nil
        {
            let layer = entry.view.layer
            let newPosition = layer.position
            let newBounds = layer.bounds
            
            let dx = entry.position.x - newPosition.x
            let dy = entry.position.y - newPosition.y
            let moved = abs(dx) > 0.5 || abs(dy) > 0.5
            let resized = abs(entry.bounds.width - newBounds.width) > 0.5 || abs(entry.bounds.height - newBounds.height) > 0.5
            let newTransform = layer.transform
            let transformed = abs(entry.transform.m41 - newTransform.m41) > 0.5 || abs(entry.transform.m42 - newTransform.m42) > 0.5
            guard (moved || resized || transformed), abs(dx) < 4000, abs(dy) < 4000 else { continue }
            
            // Drop animations UIKit already attached for this change (the sidebar's own timing), so only ours plays.
            layer.removeAnimation(forKey: "position")
            layer.removeAnimation(forKey: "bounds")
            layer.removeAnimation(forKey: "bounds.size")
            
            let isLeafContent = entry.view is UILabel || entry.view is UIButton
            
            do
            {
                var fromPosition = entry.position
                
                if isLeafContent, resized
                {
                    let oldWidth = entry.bounds.width, newWidth = newBounds.width
                    switch (entry.view as? UILabel)?.textAlignment
                    {
                    case .center?: break
                    case .right?: fromPosition.x = entry.position.x + oldWidth / 2 - newWidth / 2
                    default: fromPosition.x = entry.position.x - oldWidth / 2 + newWidth / 2
                    }
                }
                
                if abs(fromPosition.x - newPosition.x) > 0.5 || abs(fromPosition.y - newPosition.y) > 0.5
                {
                    let animation = CABasicAnimation(keyPath: "position")
                    if additive
                    {
                        animation.isAdditive = true
                        animation.fromValue = NSValue(cgPoint: CGPoint(x: fromPosition.x - newPosition.x, y: fromPosition.y - newPosition.y))
                        animation.toValue = NSValue(cgPoint: .zero)
                    }
                    else
                    {
                        animation.fromValue = NSValue(cgPoint: fromPosition)
                        animation.toValue = NSValue(cgPoint: newPosition)
                    }
                    animation.duration = duration
                    animation.timingFunction = timing
                    layer.add(animation, forKey: "sidebarGlide.position")
                }
            }
            
            if transformed
            {
                layer.removeAnimation(forKey: "transform")
                
                let animation = CABasicAnimation(keyPath: "transform")
                animation.fromValue = NSValue(caTransform3D: entry.transform)
                animation.toValue = NSValue(caTransform3D: newTransform)
                animation.duration = duration
                animation.timingFunction = timing
                layer.add(animation, forKey: "sidebarGlide.transform")
            }
            
            if resized, !isLeafContent
            {
                let animation = CABasicAnimation(keyPath: "bounds")
                animation.fromValue = NSValue(cgRect: entry.bounds)
                animation.toValue = NSValue(cgRect: newBounds)
                animation.duration = duration
                animation.timingFunction = timing
                layer.add(animation, forKey: "sidebarGlide.bounds")
            }
            
            animated += 1
            largest = max(largest, abs(dx), abs(entry.transform.m41 - newTransform.m41))
        }
        
        CATransaction.commit()
        
        debugLog("[SidebarAnimation] \(label): tracked \(self.entries.count) views, \(animated) animated, largest slide \(Int(largest)) pt")
    }
}

extension UICollectionView
{
    /// Visible cells plus visible headers and footers.
    var visibleLayoutRoots: [UIView]
    {
        return self.visibleCells
            + self.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionHeader)
            + self.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionFooter)
    }
}

extension UITableView
{
    /// Visible cells plus table header/footer and the section headers and footers.
    var visibleLayoutRoots: [UIView]
    {
        var roots: [UIView] = self.visibleCells
        
        if let header = self.tableHeaderView { roots.append(header) }
        if let footer = self.tableFooterView { roots.append(footer) }
        
        for section in 0 ..< self.numberOfSections
        {
            if let header = self.headerView(forSection: section) { roots.append(header) }
            if let footer = self.footerView(forSection: section) { roots.append(footer) }
        }
        
        return roots
    }
}
