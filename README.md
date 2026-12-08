<p align="center">
  <img src="Resources/DirList.png" alt="DirList Mac icon" width="160" height="160">
</p>

# DirList Mac

DirList Mac turns a folder on your Mac or an external drive into a searchable file list. Browse the folder tree, reveal a file in Finder, or export the whole inventory to a CSV.

The idea came from MiTeC DirList, a Windows utility for listing directory contents. DirList Mac brings that workflow to macOS with a native SwiftUI interface in English and Italian.

## Get DirList Mac

Version **0.13** runs on **macOS 14 or later**. The prebuilt app is for **Apple silicon**. [Download DirList Mac 0.13 (ZIP)](https://github.com/t4k-tools/dirlist-mac/raw/refs/heads/main/downloads/DirList-Mac-0.13-arm64.zip).

Unzip the archive and open **DirList Mac.app**. The download uses an ad hoc signature and has not been notarized by Apple. You can also build the app locally using the instructions below.

## Take inventory of a folder

1. Click **Choose Folder…** (⌘O) and select the folder you want to scan. Turn on **Include subfolders** to scan the entire tree. **Show hidden items** includes hidden files and folders.
2. Expand a folder to see its contents. The list starts in ascending order by extension. Click a column heading to sort by name, path, extension, size in bytes, or modification date. Click it again to reverse the order. Each file stays under its parent folder.
3. Type part of a name in **Search the list**, or enter an extension such as `.pdf`. Search uses the inventory already in memory, so it can find a file inside a collapsed folder without scanning the drive again.

**To find only PDF files, type `.pdf`.** Typing `pdf` also finds names like `report.pdf.txt`. In `*.pdf`, the asterisk is treated literally.

Right-click a result and choose **Show in Finder** to select the original file or **Copy Path** to paste its full path elsewhere. In the tree view, **Collapse All** takes you back to the top level.

## Reopen a saved inventory

Select **Remember the inventory for this folder** in the folder picker. After a complete scan, DirList saves a hidden file named `.dirlist.sqlite` inside the selected folder. It stores the folder hierarchy, file metadata, scan date, and scan options. You can move the folder and reopen its inventory at the new location.

When you choose the folder again, you can search the saved inventory immediately. A red **Refresh** button beside the last scan date means you’re viewing a saved snapshot. Click **Refresh** to check the drive for changes. An interrupted or incomplete scan preserves the previous complete inventory.

## Export the list

Click **Export CSV…** to save the inventory in the current sort order. With a search active, choose **Search results only** to export just the matches, or **Full list** to include every scanned item, even in collapsed folders.

The CSV records the name, parent path, extension, file or folder type, size in bytes, and modification time in UTC. Column headings follow the app language. To import the file into a spreadsheet, choose UTF-8 and a semicolon as the delimiter.

## Language and help

Click **IT / EN** beside the **?** button to switch languages. DirList Mac remembers your choice the next time it opens. Click **?** for the guide in the active language.

## Build from source

On a Mac with the Xcode Command Line Tools installed, run the following in Terminal:

```sh
git clone https://github.com/t4k-tools/dirlist-mac.git
cd dirlist-mac
./build.sh
open "DirList Mac.app"
```

The script compiles the Swift sources for the current Mac’s architecture, bundles the icon and both language catalogs, and signs the app locally. The app uses the SQLite library included with macOS.

The [Italian catalog](Resources/it.ext) and [English catalog](Resources/en.ext) are UTF-8 XML property lists. Each includes the interface text and the Markdown help guide. Edit the catalogs and rerun the build script to update the app.

— **efix**
