//
//  ConvertPathsDialog.swift
//  ConvertPathsDialog
//
//  Created by Douglas Ward on 3/19/17.
//  Copyright © 2017 ArkPhone LLC. All rights reserved.
//

import Cocoa
import MacSVGPlugin

class ConvertPathsDialog: MacSVGPlugin {

    @IBOutlet weak var convertPathsDialogWindowController: ConvertPathsDialogWindowController?

    /// Plugin menu title override
    ///
    /// - Returns: The Plugins menu title
    override func pluginMenuTitle() -> String! {
        return "Convert Selected Paths"    // override for menu plugins
    }
 
    
    /// Menu plugin flag override
    ///
    /// - Returns: true if this plugin is a menu plugin, false if a editor panel plugin
    override func isMenuPlugIn() -> Bool
    {
        return true    // override for menu plugins
    }
    
    /// Begin menu plugin override
    ///
    /// - Returns: true
    override func beginMenuPlugIn() -> Bool
    {
        // for menu plug-ins
        if convertPathsDialogWindowController?.window == nil
        {
            //let pluginNameString = self.className
            let pluginNameString = String(describing: type(of: self))
            var topLevelObjects: NSArray?
            
            let bundlePath = Bundle.main.path(forResource:pluginNameString, ofType:"plugin")
            
            let pluginBundle = Bundle(path:bundlePath!)
            
            let nibName = pluginNameString
            
            pluginBundle!.loadNibNamed(nibName, owner: self, topLevelObjects: &topLevelObjects)
        }
        
        NSApplication.shared.runModal(for:(convertPathsDialogWindowController?.window!)!)

        return true;
    }


    /// Changes all selected paths in one Undo step
    func convertSelectedPathsToAbsoluteCoordinates(actionName: String) {
        var changedPaths: [XMLElement] = []

        for case let selectedElement as NSDictionary in macSVGPluginCallbacks.selectedElementsArray
        {
            guard let pathElement = selectedElement["xmlElement"] as? XMLElement,
                    pathElement.name == "path",
                    pathElement.attribute(forName: "d") != nil,
                    let changedPath = pathElement.copy() as? XMLElement else { continue }

            let segments = macSVGPluginCallbacks.convert(toAbsoluteCoordinates: pathElement)
            changedPath.attribute(forName: "d")?.stringValue = macSVGPluginCallbacks.pathString(withPathSegmentsArray: segments as? [Any])
            changedPaths.append(changedPath)
        }

        macSVGPluginCallbacks.changeElements(toCopies: changedPaths, actionName: actionName)
    }

}
