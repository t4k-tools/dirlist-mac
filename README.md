# DirList Mac

DirList Mac turns a folder on your Mac or an external drive into a searchable file list. Browse the folder tree, reveal a file in Finder, or export the whole inventory to a CSV.

The idea came from MiTeC DirList, a Windows utility for listing directory contents. DirList Mac brings that workflow to macOS with a native SwiftUI interface in English and Italian.

## Take inventory of a folder

1. Click **Choose Folder…** (⌘O) and select the folder you want to scan. Turn on **Include subfolders** to scan the entire tree. **Show hidden items** includes hidden files and folders.
2. Expand a folder to see its contents. The list starts in ascending order by extension. Click a column heading to sort by name, path, extension, size in bytes, or modification date. Click it again to reverse the order. Each file stays under its parent folder.
3. Type part of a name in **Search the list**, or enter an extension such as `.pdf`. Search uses the inventory already in memory, so it can find a file inside a collapsed folder without scanning the drive again.

Right-click a result and choose **Show in Finder** to select the original file or **Copy Path** to paste its full path elsewhere. In the tree view, **Collapse All** takes you back to the top level.

## Export the list

Click **Export CSV…** to save the inventory in the current sort order. If a search is active, **Export Full CSV…** still includes every scanned item, including files in collapsed folders.

The CSV records the name, parent path, extension, file or folder type, size in bytes, and modification time in UTC. Column headings follow the app language. To import the file into a spreadsheet, choose UTF-8 and a semicolon as the delimiter.

## Language and help

Click **IT / EN** beside the **?** button to switch languages. DirList Mac remembers your choice the next time it opens. Click **?** for the guide in the active language.

## Project status

The current app is version **0.11** and targets **macOS 14 or later**. This repository currently contains the project overview.
