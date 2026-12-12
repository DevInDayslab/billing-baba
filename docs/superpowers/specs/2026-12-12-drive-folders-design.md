# Drive: folders and full file control

Approved in conversation on 2026-12-12.

## Why

Drive is one flat list. The business needs to organise its documents with the
same control Google Drive gives: folders, moving things around, and recovering
what was deleted. Google Drive is the reference for layout and behaviour.

## Goals

- Folders nested to any depth, with breadcrumbs and an optional folder colour.
- A **New** button: new folder, upload files, upload a folder. Dragging files and
  folders in from Windows does the same as uploading them.
- Desktop left rail inside Drive: My Drive, Recent, Starred, Trash, storage bar.
- List and grid views, sortable, with Type and Date filters.
- Item actions (right-click and the three-dot menu): open, preview, rename, move,
  make a copy (files), star, download, share (files), details, delete.
- Multi-select (Ctrl, Shift, Ctrl+A), drag onto a folder to move, and keyboard
  shortcuts (Enter, F2, Delete, Esc).
- Folders download as a zip.
- Trash: restore or delete forever. Items are removed for good after 30 days.
- Mobile has the same features, using long-press for selection and a + button.

## Non-goals

Editing documents, public links, offline use, per-folder or per-file access.

## Anti-goals

- Losing or hiding any existing file. Current files appear in My Drive.
- Changing who can use Drive.

## Constraints

- Access is unchanged: a person has the whole Drive or none of it.
- The plan rules are unchanged: view-only for 45 days after the plan ends, so
  every new write action (create, rename, move, copy, star, trash, restore) is
  blocked then. Download stays unavailable or available exactly as Open is today.
- The 2 GB limit covers copies and anything in Trash.
- Drive stays online only.
- WhatsApp keeps working. New WhatsApp files go into a "WhatsApp" folder in
  My Drive. Search finds files in any folder and never returns trashed ones. A
  delete confirmed on WhatsApp moves the file to Trash.
- Files stored by a business that is deleted, including trashed ones, must still
  be removed by account deletion.
- All files and folders must be reachable; today only the newest 100 show.

## Approaches

1. **Folder records on the server, files point to a folder (chosen).** Rename and
   move change one row and no stored file is touched. Needs a migration.
2. **Folder paths written into each file's record.** No folder table, but renaming
   or moving a folder rewrites every file under it, and empty folders cannot
   exist.
3. **Mirror the folders in file storage.** Rename and move would copy stored
   objects, which is slow and can half-fail.

Option 1 was chosen by the builder; the conversation settled behaviour, not
storage.

## Behaviour decided by the builder

These were not discussed and can be changed.

- Two items in the same folder may share a name, as in Google Drive.
- A folder cannot be moved into itself or its own subfolders.
- Trashing a folder trashes everything in it; restoring brings it all back. If
  the original parent no longer exists, the item returns to My Drive.
- The "WhatsApp" folder is an ordinary folder. If it is renamed or moved, new
  files follow it; if it is deleted, a new one is made when the next file arrives.
- Starred items are shared by everyone with Drive access.
- Preview covers images and PDFs; other types open in the computer's own app.
- "Recent" lists files by last change.
- Upload shows progress for each file and can be cancelled; one failed file does
  not stop the rest.

## Left to the builder

Table and endpoint design, widget structure, how zips are produced, and which
package handles dragging from Windows.
