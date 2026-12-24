import AppKit
import SwiftUI

enum Wallpaper {
    @MainActor static func apply(_ board: Board, to screen: NSScreen) throws {
        let workspace = NSWorkspace.shared
        let folder = Storage.root.appendingPathComponent("Backgrounds")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let imageURL: URL
        if let name = board.wallpaperFile {
            imageURL = Storage.images.appendingPathComponent(name)
        } else {
            let shade = Backdrop(rawValue:board.backdrop ?? "") ?? .ink
            imageURL = folder.appendingPathComponent(shade.rawValue + ".png")
            if !FileManager.default.fileExists(atPath:imageURL.path) {
                let size = NSSize(width:1600,height:1000)
                let image = NSImage(size:size)
                image.lockFocus()
                NSColor(shade.color).setFill()
                NSBezierPath(rect:NSRect(origin:.zero,size:size)).fill()
                image.unlockFocus()
                guard let tiff = image.tiffRepresentation,
                      let png = NSBitmapImageRep(data:tiff)?.representation(using:.png,properties:[:])
                else { throw CocoaError(.fileWriteUnknown) }
                try png.write(to:imageURL,options:.atomic)
            }
        }
        let original = workspace.desktopImageURL(for:screen)
        try workspace.setDesktopImageURL(imageURL,for:screen,options:[
            .imageScaling:NSImageScaling.scaleProportionallyUpOrDown.rawValue,
            .allowClipping:board.wallpaperFile == nil,.fillColor:NSColor.black
        ])
        if let original, !original.path.hasPrefix(Storage.root.path+"/") {
            UserDefaults.standard.set(original,forKey:"previousDesktopURL")
        }
    }
}
