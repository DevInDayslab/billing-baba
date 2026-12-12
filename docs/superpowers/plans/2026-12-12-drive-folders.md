# Drive Folders and File Control Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn Billing Baba Drive from a flat file list into a Google Drive style file manager with folders, Trash and full item actions.

**Architecture:** A new `drive_folders` table; files point to a folder. All tree rules (moves, cycles, trash, restore, purge) live in one server service over a primitive store. The client loads the whole tree once (`GET /drive/tree`) and derives every view from it in pure Dart; only content search goes back to the server.

**Tech Stack:** Fastify, Drizzle, Postgres, bun test; Flutter, Riverpod, dio, `archive` (zip), new dependency `desktop_drop`.

**Spec:** `docs/superpowers/specs/2026-12-12-drive-folders-design.md`

## Global Constraints

- Access is all or nothing; `DriveAccessService` is not changed.
- Every new write route resolves scope with mode `'write'`; `GET /tree` uses `'read'`.
- Quota is 2 GB (`DRIVE_QUOTA_BYTES`) and counts copies and trashed files. `file_count` excludes trashed files.
- Trash retention is 30 days (`DRIVE_TRASH_DAYS = 30`).
- Names are trimmed, 1–120 characters. Duplicate names are allowed.
- System folder: key `whatsapp`, name `WhatsApp`.
- Folder colours are `#RRGGBB` or null.
- Existing endpoints keep their behaviour for installed apps: `GET /files`, `PUT /files` (no `folder_id` means My Drive), `DELETE /files/:id` (permanent).
- JSON is snake_case, matching `drive.routes.ts`.
- Drive stays online only (`OfflineRequiredNotice`); no Drift tables.
- Account and business deletion need no change: `account-purge.ts` finds `drive_folders` and `drive_files` by `business_id`, and stored objects through `media_assets`. Every new file (including copies) must therefore get a `media_assets` row with its `business_id` (`markReady` does this).
- API paths below are relative to `apps/api`, client paths to `apps/client`.
- Commit only the files of the task. The working tree has unrelated uncommitted changes in `lib/shared/widgets/` and `test/shared/widgets/`; leave them alone.

## Review Focus

1. Zip download of a folder holding two files with the same name: both are in the zip (`bill.pdf`, `bill (1).pdf`). Task 11.
2. Zip or download of a file or folder named `..` or containing `/ \ : * ? " < > |`: saved under a safe name, never outside the chosen place. Task 11.
3. The target folder is trashed while an upload is running: the file lands in My Drive, not inside Trash. Task 3.
4. A dropped or picked folder containing empty, unreadable or blocked files: the rest upload and each failure is listed. Task 10.
5. Acting on an item another person already deleted: "not found" message and the view reloads. Task 8.

## File Structure

**API**

- `drizzle/migrations/0115_drive_folders.sql`, `meta/_journal.json`, `src/db/schema/whatsapp/tables.ts`: schema.
- `src/modules/drive/drive.types.ts`: shared types and store interface.
- `src/modules/drive/drive-library.service.ts` (new): tree rules.
- `src/modules/drive/drive.repository.ts`: SQL.
- `src/modules/drive/drive.service.ts`: bytes (upload, copy, delete objects).
- `src/modules/drive/drive.routes.ts`: HTTP.
- `src/modules/drive/drive-trash.scheduler.ts` (new): 30 day purge.

**Client** (`lib/features/drive/`)

- `domain/drive_models.dart`, `domain/drive_library.dart` (new, pure view logic), `domain/drive_selection.dart` (new).
- `data/drive_api.dart`, `data/drive_zip.dart` (new).
- `application/drive_providers.dart`, `application/drive_actions.dart` (new), `application/drive_upload_queue.dart` (new).
- `presentation/drive_page.dart`: gating, banner, messages only.
- `presentation/drive_browser.dart` (new): layout and navigation state.
- `presentation/drive_rail.dart`, `drive_items_view.dart`, `drive_item_menu.dart`, `drive_dialogs.dart`, `drive_preview.dart`, `drive_upload_panel.dart`, `drive_drop_zone.dart` (all new).

---

### Task 1: Schema and tree-aware store

**Files:**
- Create: `drizzle/migrations/0115_drive_folders.sql`
- Modify: `drizzle/migrations/meta/_journal.json` (idx 115, `when` 1792040000000), `src/db/schema/whatsapp/tables.ts`, `src/modules/drive/drive.types.ts`, `src/modules/drive/drive.repository.ts`, `tests/unit/drive/fakes.ts`
- Test: `tests/unit/drive/drive-service.test.ts`

**Interfaces (Produces):**

```ts
export const DRIVE_TRASH_DAYS = 30;
export type DriveFolder = {
  id: string; accountId: string; businessId: string; parentId: string | null;
  name: string; color: string | null; starred: boolean; systemKey: string | null;
  createdAt: Date; updatedAt: Date; trashedAt: Date | null; trashRootId: string | null;
};
// DriveFile gains: folderId: string | null; starred: boolean; updatedAt: Date;
// trashedAt: Date | null; trashRootId: string | null
export type DriveFolderPatch = Partial<Pick<DriveFolder,'name'|'color'|'parentId'|'starred'|'trashedAt'|'trashRootId'>>;
export type DriveFilePatch = Partial<Pick<DriveFile,'title'|'folderId'|'starred'|'trashedAt'|'trashRootId'>>;
export interface DriveLibraryStore {
  withLock<T>(accountId: string, work: (tx: DriveLibraryStore) => Promise<T>): Promise<T>;
  listFolders(scope: DriveScope): Promise<DriveFolder[]>;          // trashed included
  listFiles(scope: DriveScope): Promise<DriveFile[]>;              // ready, not deleted; trashed included
  insertFolder(scope: DriveScope, f: { id: string; parentId: string | null; name: string; systemKey: string | null }): Promise<DriveFolder>;
  patchFolders(scope: DriveScope, ids: string[], patch: DriveFolderPatch): Promise<void>;  // sets updatedAt
  patchFiles(scope: DriveScope, ids: string[], patch: DriveFilePatch): Promise<void>;      // sets updatedAt
  deleteFolders(scope: DriveScope, ids: string[]): Promise<void>;
  deleteFiles(scope: DriveScope, ids: string[]): Promise<DriveFile[]>;  // sets deletedAt, marks media_assets deleted
  listExpiredTrash(before: Date): Promise<DriveScope[]>;           // distinct scopes with trash older than `before`
}
```

`DbDriveStore` and `FakeDriveStore` implement both `DriveStore` and `DriveLibraryStore`. `ReserveInput` gains `folderId: string | null`.

- [ ] **Step 1: Write the migration.** Table `drive_folders` (columns as `DriveFolder`, snake_case, timestamps with time zone, `starred boolean not null default false`). No foreign keys (account purge finds rows by `business_id`). Partial unique index on `(business_id, system_key)` where `system_key is not null and trashed_at is null`; index on `(business_id, account_id)`. On `drive_files` add `folder_id uuid`, `starred boolean not null default false`, `updated_at timestamptz`, `trashed_at`, `trash_root_id uuid`; backfill `updated_at = created_at`, then `not null default now()`. Every statement `IF NOT EXISTS`, separated by `--> statement-breakpoint` as in `0099_ai_drive.sql`. Mirror in the Drizzle schema.

- [ ] **Step 2: Write the failing test**

```ts
test('a trashed file is hidden from search and get but still uses space', async () => {
  const saved = await drive.save(scope, pdf('bill', 100));
  if (!saved.ok) throw new Error('save failed');
  await store.patchFiles(scope, [saved.file.id], { trashedAt: new Date(), trashRootId: saved.file.id });
  expect(await drive.search(scope, { terms: [], limit: 10 })).toEqual([]);
  expect(await drive.get(scope, saved.file.id)).toBeNull();
  expect(await drive.usage(scope.accountId)).toMatchObject({ usedBytes: 100, files: 0 });
});
```

`scope` and `pdf` follow the helpers already in that test file.

- [ ] **Step 3: Run** `bun test tests/unit/drive` — expect FAIL (`patchFiles` missing).
- [ ] **Step 4: Implement** the types and both stores. `search`, `get` and `count` add `trashed_at is null`; `usedBytes` and `reserve` do not. `withLock` is a transaction holding the same advisory lock `reserve` uses (`drive:<accountId>`).
- [ ] **Step 5: Run** `bun test tests/unit/drive` and `bun run typecheck` — expect PASS.
- [ ] **Step 6: Commit** `feat(drive): folder schema and tree-aware store`

### Task 2: Library service (folders, move, trash)

**Files:**
- Create: `src/modules/drive/drive-library.service.ts`
- Test: `tests/unit/drive/drive-library.test.ts`

**Interfaces:**
- Consumes: `DriveLibraryStore`, `StorageProvider.delete`.
- Produces:

```ts
export type DriveItems = { fileIds: string[]; folderIds: string[] };
export class DriveLibraryService {
  constructor(store: DriveLibraryStore, provider: StorageProvider, now?: () => Date);
  tree(scope): Promise<{ folders: DriveFolder[]; files: DriveFile[] }>;
  createFolder(scope, input: { id?: string; name: string; parentId: string | null }): Promise<DriveFolder>;
  updateFolder(scope, id, patch: { name?: string; color?: string | null; parentId?: string | null; starred?: boolean }): Promise<DriveFolder>;
  updateFile(scope, id, patch: { title?: string; folderId?: string | null; starred?: boolean }): Promise<DriveFile>;
  trash(scope, items: DriveItems): Promise<void>;
  restore(scope, items: DriveItems): Promise<void>;
  deleteForever(scope, items: DriveItems): Promise<number>;   // bytes freed
  emptyTrash(scope): Promise<number>;
  purgeExpired(): Promise<number>;                            // files removed
  whatsAppFolderId(scope): Promise<string>;                   // creates if missing or trashed
}
```

Errors are `AppError`: `NOT_FOUND` 404 (unknown or trashed target), `DRIVE_INVALID_MOVE` 400 ("A folder cannot be moved into itself."), `DRIVE_INVALID_NAME` 400.

Rules:
- `createFolder` with an `id` that already exists in the scope returns that folder (safe retry).
- Trashing an item sets `trashedAt` and `trashRootId = its id`; for a folder, every descendant not already trashed gets the same `trashRootId`.
- Restore acts on trash roots: clears all rows with that `trashRootId`; a root whose parent is missing or trashed moves to My Drive.
- Delete forever acts on trash roots only and removes all rows with that `trashRootId`, then the stored objects. A separately trashed item inside that folder stays in Trash.
- `emptyTrash` and `purgeExpired` use delete forever; purge takes roots with `trashedAt < now - 30 days`.

- [ ] **Step 1: Write the failing tests** (helpers `folder(name, parent?)` and `file(folderId)` at the top of the file)

```ts
test('a folder cannot move into itself or a subfolder', async () => {
  const a = await folder('A'); const b = await folder('B', a.id);
  for (const target of [a.id, b.id])
    await expect(lib.updateFolder(scope, a.id, { parentId: target })).rejects.toMatchObject({ code: 'DRIVE_INVALID_MOVE' });
});
test('trashing a folder trashes its contents and restore brings them back', async () => {
  const a = await folder('A'); const b = await folder('B', a.id); const f = await file(b.id);
  await lib.trash(scope, { fileIds: [], folderIds: [a.id] });
  const t = await lib.tree(scope);
  expect([...t.folders, ...t.files].map((x) => x.trashRootId)).toEqual([a.id, a.id, a.id]);
  await lib.restore(scope, { fileIds: [], folderIds: [a.id] });
  expect((await lib.tree(scope)).files[0]).toMatchObject({ id: f.id, folderId: b.id, trashedAt: null });
});
test('restore goes to My Drive when the parent is gone', async () => {
  const a = await folder('A'); const f = await file(a.id);
  await lib.trash(scope, { fileIds: [f.id], folderIds: [] });
  await lib.trash(scope, { fileIds: [], folderIds: [a.id] });
  await lib.deleteForever(scope, { fileIds: [], folderIds: [a.id] });
  await lib.restore(scope, { fileIds: [f.id], folderIds: [] });
  expect((await lib.tree(scope)).files[0]?.folderId).toBeNull();
});
test('purge removes only trash older than 30 days and its stored objects', async () => { /* two files trashed at now-31d and now-29d; expect purgeExpired() === 1 and one object left in FakeProvider */ });
test('the WhatsApp folder is reused after rename and recreated after trash', async () => {
  const first = await lib.whatsAppFolderId(scope);
  await lib.updateFolder(scope, first, { name: 'Bills' });
  expect(await lib.whatsAppFolderId(scope)).toBe(first);
  await lib.trash(scope, { fileIds: [], folderIds: [first] });
  expect(await lib.whatsAppFolderId(scope)).not.toBe(first);
});
test('a blank name is refused and another business sees nothing', async () => { /* createFolder('   ') rejects DRIVE_INVALID_NAME; tree(otherScope) is empty; updateFile(otherScope, …) rejects NOT_FOUND */ });
```

- [ ] **Step 2: Run** `bun test tests/unit/drive/drive-library.test.ts` — expect FAIL (module missing).
- [ ] **Step 3: Implement.** Every mutation runs inside `store.withLock`, loads the lists once, decides in memory, then patches. Delete stored objects after the lock is released.
- [ ] **Step 4: Run the tests** — expect PASS.
- [ ] **Step 5: Commit** `feat(drive): folder, move and trash rules`

### Task 3: Uploads into folders and copies

**Files:**
- Modify: `src/modules/drive/drive.service.ts`, `src/modules/media/save-held.ts`, `src/modules/whatsapp/whatsapp.worker.ts`, `tests/unit/drive/fakes.ts` (`FakeProvider.copy`)
- Test: `tests/unit/drive/drive-service.test.ts`

**Interfaces:**
- Consumes: `DriveLibraryService.whatsAppFolderId`.
- Produces:

```ts
// DriveService options gain: library?: Pick<DriveLibraryService,'whatsAppFolderId'>
export type DriveDestination = { folderId: string | null } | 'whatsapp';
// SaveInput.destination?: DriveDestination   (default { folderId: null })
// saveStream input.destination?: DriveDestination
copy(scope: DriveScope, id: string, folderId?: string | null):
  Promise<SaveResult | { ok: false; reason: 'not_found' }>;
```

- [ ] **Step 1: Write the failing tests**

```ts
test('held WhatsApp files go into the WhatsApp folder', /* saveHeldToDrive → file.folderId === await lib.whatsAppFolderId(scope) */);
test('an app upload keeps its file name as the title', async () => {
  // enrich returns { title: 'AI title', summary: 'gst' }
  // saveStream(originalName 'rent.pdf', destination { folderId: a.id })
  // → title 'rent', folderId a.id, search(['gst']) finds it
});
test('a folder trashed during the upload leaves the file in My Drive', /* trash the folder from inside the body generator; expect folderId null */);
test('an upload into an unknown or trashed folder goes to My Drive', /* folderId null */);
test('copy duplicates bytes and counts against the quota', async () => {
  // title 'bill' → 'Copy of bill', same folderId, two objects, usedBytes doubled
  // with quota 150 and a 100 byte file → { ok: false, reason: 'quota' }
});
```

- [ ] **Step 2: Run** `bun test tests/unit/drive` — expect FAIL.
- [ ] **Step 3: Implement.** Uploads through `saveStream` keep the file-name title; `enrich` still fills category, summary, keywords, text and date. Web upload link uses `destination: 'whatsapp'`; `saveHeldToDrive` does too. Resolve the folder before `reserve`, and re-check it after `markReady`. `copy` reserves first, then `provider.copy({ sourceKey, destinationKey })`, releasing on failure.
- [ ] **Step 4: Run** `bun test tests/unit/drive tests/unit/media tests/unit/ai-assistant` — expect PASS (update expectations that relied on AI titles for streamed uploads).
- [ ] **Step 5: Commit** `feat(drive): upload into folders, copy files`

### Task 4: Routes

**Files:**
- Modify: `src/modules/drive/drive.routes.ts`
- Test: `tests/unit/drive/drive-routes.test.ts`

**Interfaces:**
- Consumes: Tasks 2 and 3. `createDriveAppRoutes` deps gain `library: DriveLibraryService`.
- Produces:

| Route | Body / query | `data` |
|---|---|---|
| `GET /tree` | | `{folders, files}` |
| `POST /folders` | `{id?, name, parent_id}` | folder |
| `PATCH /folders/:id` | `{name?, color?, parent_id?, starred?}` | folder |
| `PATCH /files/:id` | `{title?, folder_id?, starred?}` | file |
| `POST /files/:id/copy` | `{folder_id?}` | `{file, usage}` |
| `POST /trash` | `{file_ids, folder_ids}` | `{}` |
| `POST /trash/restore` | same | `{}` |
| `POST /trash/delete` | same | `{freed_bytes}` |
| `POST /trash/empty` | | `{freed_bytes}` |
| `PUT /files` | adds `folder_id` | unchanged |

Folder JSON: `id, parent_id, name, color, starred, created_at, updated_at, trashed_at, trash_root_id`. File JSON adds `folder_id, starred, updated_at, trashed_at, trash_root_id, extension` (from the storage key). Id arrays are uuids, at most 500 each.

- [ ] **Step 1: Write failing tests:** `GET /tree` returns both lists with the new fields for staff with a grant; staff without a grant get 403 `DRIVE_ACCESS_DENIED` on every new route; in the read-only window `GET /tree` is 200 and each write route is 403 `DRIVE_READ_ONLY`; moving a folder into itself is 400 `DRIVE_INVALID_MOVE`; `DELETE /files/:id` still frees space.
- [ ] **Step 2: Run** `bun test tests/unit/drive/drive-routes.test.ts` — expect FAIL.
- [ ] **Step 3: Implement** with zod schemas and `scopeOf`; wire `DriveLibraryService` in `createDriveRoutes`.
- [ ] **Step 4: Run** tests and `bun run verify` — expect PASS.
- [ ] **Step 5: Commit** `feat(drive): folder, trash and copy endpoints`

### Task 5: WhatsApp delete goes to Trash, and the purge scheduler

**Files:**
- Create: `src/modules/drive/drive-trash.scheduler.ts`
- Modify: `src/server.ts`, `src/modules/ai-assistant/actions/confirmation.ts`, `src/modules/ai-assistant/tools/drive-tools.ts`, `src/modules/ai-assistant/system-prompt.ts`, `src/modules/whatsapp/whatsapp.worker.ts`, `src/modules/media/save-held.ts`, `src/modules/drive/drive.service.ts` (warning text)
- Test: `tests/unit/ai-assistant/drive-tools.test.ts`

**Interfaces:**
- Produces: `DriveRemover` becomes `{ trash(scope, fileId): Promise<{ title: string; fileSize: number } | null> }`; `startDriveTrashScheduler(app: FastifyInstance, config: AppConfig): void`.

Copy:
- Preview: `It moves to Trash and is removed for good after 30 days.` (replaces "This cannot be undone. It frees up the space.")
- Reply: `🗑️ Moved "<title>" to Trash in your Drive.`
- Full or near-full messages: `Delete files you no longer need and empty Trash` in place of "Delete files you no longer need".

- [ ] **Step 1: Write failing tests:** preview contains the new line; confirming leaves the file in `tree(scope).files` with `trashedAt` set and absent from `drive_search`.
- [ ] **Step 2: Run** `bun test tests/unit/ai-assistant` — expect FAIL.
- [ ] **Step 3: Implement.** Scheduler copies the shape of `recycle-bin.scheduler.ts` (first run after 60 s, then every 6 h, no overlap) and is started beside it in `server.ts`; it does nothing without database and storage.
- [ ] **Step 4: Run** `bun run test:unit` and `bun run verify` — expect PASS.
- [ ] **Step 5: Commit** `feat(drive): trash from WhatsApp and 30 day purge`

### Task 6: Client models, view logic and API

**Files:**
- Modify: `lib/features/drive/domain/drive_models.dart`, `data/drive_api.dart`, `application/drive_providers.dart`, `lib/core/network/api_endpoints.dart`
- Create: `lib/features/drive/domain/drive_library.dart`
- Test: `test/features/drive/drive_library_test.dart`

**Interfaces (Produces):**

```dart
// DriveFile adds: folderId, starred, updatedAt, trashedAt, trashRootId, extension
class DriveFolder { String id; String? parentId; String name; String? color; bool starred; DateTime createdAt, updatedAt; DateTime? trashedAt; String? trashRootId; }
sealed class DriveItem { String id; String name; DateTime updatedAt; int size; bool starred; } // DriveFolderItem(folder), DriveFileItem(file)
enum DriveView { myDrive, recent, starred, trash }
enum DriveSort { name, modified, size }
enum DriveType { folder, pdf, image, document, spreadsheet, video, audio, other }
class DriveLibrary {
  DriveLibrary(List<DriveFolder> folders, List<DriveFile> files);
  List<DriveItem> children(String? folderId);
  List<DriveItem> recent();          // files only, newest change first, max 50
  List<DriveItem> starred();
  List<DriveItem> trash();           // trash roots only
  List<DriveFolder> path(String? folderId);   // root first
  List<DriveFolder> moveTargets(Iterable<DriveItem> moving);  // excludes self and descendants
  int folderSize(String folderId);
}
List<DriveItem> arrange(List<DriveItem> items, {required DriveSort sort, required bool ascending, DriveType? type, DateTime? since});
// DriveApi: tree(), createFolder, updateFolder, updateFile, copyFile, trash, restore,
// deleteForever, emptyTrash, upload(..., String? folderId)
final driveTreeProvider = FutureProvider.autoDispose<DriveLibrary>(…);
final driveSearchProvider = FutureProvider.autoDispose.family<List<DriveFile>, String>(…);
```

`refreshDrive` invalidates usage, tree, search and me. `driveFilesProvider` is removed in Task 7.

- [ ] **Step 1: Write failing tests:** `children(null)` excludes trashed items and includes an item whose `folderId` names a folder that does not exist; `trash()` lists a trashed folder once, not its contents; `path(c)` is `[a, b, c]` and terminates on a corrupt parent cycle; `moveTargets([a])` excludes `a` and `b`; `folderSize(a)` sums nested files; `arrange` keeps folders before files in both directions and compares names case-insensitively.
- [ ] **Step 2: Run** `flutter test test/features/drive/drive_library_test.dart` — expect FAIL.
- [ ] **Step 3: Implement.** New `DRIVE_*` error codes need no change in `DriveApi._run`; endpoints go beside the existing `drive*` constants.
- [ ] **Step 4: Run** the test — expect PASS.
- [ ] **Step 5: Commit** `feat(drive): client tree model and API`

### Task 7: Desktop browser (rail, breadcrumbs, list and grid, filters, search)

**Files:**
- Create: `presentation/drive_browser.dart`, `drive_rail.dart`, `drive_items_view.dart`
- Modify: `presentation/drive_page.dart` (remove `_DriveContent`, `_FileList`, `_FileTile`; show `DriveBrowser(me: me, isDesktop: isDesktop)`), `application/drive_providers.dart`
- Test: `test/features/drive/drive_page_test.dart`

**Interfaces:**
- Consumes: Task 6.
- Produces: `DriveBrowser` (state: `DriveView view`, `String? folderId`, sort, filters, grid flag); `DriveItemsView({required List<DriveItem> items, required bool grid, required ValueChanged<DriveItem> onActivate, required Widget Function(DriveItem) menuFor})`.

Layout: full width (drop the 900 px limit); rail 220 px with New button, My Drive, Recent, Starred, Trash, usage bar; toolbar with breadcrumbs, search, Type and Date (Today, Last 7 days, Last 30 days, This year) dropdowns, list/grid toggle, details toggle, Manage access (owner). List columns: Name, Modified, Size, menu; header click sorts. Grid shows folders above files. The list/grid choice is saved in `shared_preferences` (`drive_grid_view`). Category chips are replaced by the Type filter.

- [ ] **Step 1: Update and extend widget tests:** override `driveTreeProvider` instead of `driveFilesProvider`; keep the locked, no-access, usage and view-only assertions (`Upload`/`New` absent when read-only); replace the chip test with: a folder row opens on double tap and the breadcrumb returns; rail Trash shows only trash roots; Type = Image hides the PDF.
- [ ] **Step 2: Run** `flutter test test/features/drive/drive_page_test.dart` — expect FAIL.
- [ ] **Step 3: Implement.** Build the list with `ListView.builder`/`GridView.builder`. Empty states per view (`Your Drive is empty`, `This folder is empty`, `Trash is empty`). Search results come from `driveSearchProvider` and replace the current view while the query is non-empty.
- [ ] **Step 4: Run** `flutter test test/features/drive` and `flutter analyze lib/features/drive` — expect PASS.
- [ ] **Step 5: Commit** `feat(drive): file manager layout`

### Task 8: Item actions and dialogs

**Files:**
- Create: `presentation/drive_item_menu.dart`, `drive_dialogs.dart`, `application/drive_actions.dart`
- Modify: `presentation/drive_browser.dart`
- Test: `test/features/drive/drive_actions_test.dart`

**Interfaces:**
- Produces:

```dart
enum DriveAction { open, preview, rename, move, copy, star, colour, download, share, details, trash, restore, deleteForever }
List<DriveAction> driveActionsFor(List<DriveItem> selection, {required bool canWrite, required bool inTrash});
class DriveActions { DriveActions(this.api); Future<void> createFolder(String name, String? parentId); Future<void> rename(DriveItem item, String name); Future<void> move(List<DriveItem> items, String? folderId); Future<void> copy(List<DriveItem> files); Future<void> setStarred(List<DriveItem> items, bool starred); Future<void> setColour(DriveFolder folder, String? colour); Future<void> trash(List<DriveItem> items); Future<void> restore(List<DriveItem> items); Future<void> deleteForever(List<DriveItem> items); Future<void> emptyTrash(); }
```

- [ ] **Step 1: Write failing tests** for `driveActionsFor`: single file has copy and share, no colour; single folder has colour, no copy, no share; several items have no rename or preview; in Trash only restore, deleteForever, details; `canWrite: false` leaves only open, preview, download, details. Add one widget test: renaming an item whose API call throws `DriveException('File not found', code: 'NOT_FOUND')` shows that message and reloads the tree.
- [ ] **Step 2: Run** — expect FAIL.
- [ ] **Step 3: Implement.** The same menu serves right-click and the three-dot button. New button: New folder (dialog prefilled `Untitled folder`, text selected), Upload files, Upload folder. Move dialog is a folder tree from `moveTargets` with My Drive at the top. Trash needs no confirmation and shows a snackbar with Undo; Delete forever and Empty Trash confirm and say it cannot be undone. Details panel: name, type, category, size, location, created, modified, summary. Every failure goes through the existing `_fail` logic (moved into the browser) and then `refreshDrive`.
- [ ] **Step 4: Run** `flutter test test/features/drive` — expect PASS.
- [ ] **Step 5: Commit** `feat(drive): file and folder actions`

### Task 9: Multi-select, drag to move, keyboard

**Files:**
- Create: `domain/drive_selection.dart`
- Modify: `presentation/drive_items_view.dart`, `drive_browser.dart`
- Test: `test/features/drive/drive_selection_test.dart`

**Interfaces (Produces):**

```dart
class DriveSelection {
  const DriveSelection([this.ids = const {}, this.anchor]);
  DriveSelection tap(String id, List<String> visible, {bool ctrl = false, bool shift = false});
  DriveSelection all(List<String> visible);
}
```

- [ ] **Step 1: Write failing tests:** plain tap replaces; Ctrl toggles; Shift selects the range from the anchor in either direction; Shift with a missing anchor selects just the item; `all` selects every visible id.
- [ ] **Step 2: Run** — expect FAIL.
- [ ] **Step 3: Implement.** Click selects, double click opens. Right-click on an unselected item selects it first. `Draggable`/`DragTarget` on folder rows, breadcrumbs and rail My Drive; a drop onto a selected folder is ignored. Keys: Enter open, F2 rename, Delete trash, Ctrl+A all, Esc clear; inactive while a text field has focus. Selection clears on navigation. A selection bar shows the count and bulk actions.
- [ ] **Step 4: Run** `flutter test test/features/drive` — expect PASS.
- [ ] **Step 5: Commit** `feat(drive): selection, drag to move, shortcuts`

### Task 10: Upload queue, folder upload, drag from Windows

**Files:**
- Create: `application/drive_upload_queue.dart`, `presentation/drive_upload_panel.dart`, `drive_drop_zone.dart`
- Modify: `presentation/drive_browser.dart`, `drive_page.dart` (remove `_UploadDialog`), `data/drive_api.dart` (`CancelToken` on upload), `pubspec.yaml` (`flutter pub add desktop_drop`)
- Test: `test/features/drive/drive_upload_queue_test.dart`

**Interfaces (Produces):**

```dart
class UploadPlanEntry { String path; String name; List<String> folders; } // folders relative to the target
Future<List<UploadPlanEntry>> planUploads(List<String> paths);  // files and directories; does not follow links
class DriveUploadQueue extends ChangeNotifier {
  DriveUploadQueue({required CreateFolder createFolder, required UploadFile upload});
  List<UploadJob> get jobs;            // name, progress 0..1, status queued|uploading|done|failed|cancelled, error
  Future<void> add(List<UploadPlanEntry> entries, {required String? folderId});
  void cancel(UploadJob job);
}
typedef CreateFolder = Future<String> Function(String name, String? parentId);
typedef UploadFile = Future<void> Function(String path, String name, String? folderId, void Function(double) onProgress, CancelToken cancel);
```

- [ ] **Step 1: Write failing tests:** a temp directory `GST/2026/a.pdf` plans `folders: ['GST','2026']`; an empty directory creates no job and no error; two files in one directory create that folder once; one failing upload is marked failed with its message and the next still runs; a zero byte file is failed with `This file is empty.`; cancel marks the job cancelled and continues; `DRIVE_FULL` fails the remaining jobs with the same message.
- [ ] **Step 2: Run** — expect FAIL.
- [ ] **Step 3: Implement.** One upload at a time. The queue lives in a provider that is not auto-disposed, so leaving Drive does not stop it. Panel bottom right, collapsible. Drop zone (Windows/macOS only) targets the current folder; disabled when read-only or in Trash. Upload files uses `FilePicker.pickFiles()` multi-select; Upload folder uses `FilePicker.getDirectoryPath()` and is shown on desktop only (phones do not give apps direct folder access).
- [ ] **Step 4: Run** `flutter test test/features/drive` — expect PASS.
- [ ] **Step 5: Commit** `feat(drive): upload queue, folder upload, drag and drop`

### Task 11: Open, preview, download, share, zip

**Files:**
- Create: `data/drive_zip.dart`, `presentation/drive_preview.dart`
- Modify: `presentation/drive_browser.dart`; move `driveFileName` and `driveMimeType` into `domain/drive_library.dart`
- Test: `test/features/drive/drive_zip_test.dart`

**Interfaces (Produces):**

```dart
String safeDriveName(String name);             // strips \/:*?"<>| and control chars; '', '.', '..' become 'file'
String driveFileName(DriveFile file);          // safe title + '.extension' unless already there
Map<DriveFile, String> zipEntries(DriveLibrary library, DriveFolder folder); // relative paths, de-duplicated 'name (1).ext'
Future<File> buildZip(Map<DriveFile, String> entries, Future<void> Function(DriveFile, String path) fetch, {required String target});
```

- [ ] **Step 1: Write failing tests:** two files titled `bill` give `bill.pdf` and `bill (1).pdf`; a folder named `..` and a title `a/b` produce no entry containing `..` as a segment or an extra separator; trashed children are left out; a failed fetch deletes the partial zip and rethrows.
- [ ] **Step 2: Run** — expect FAIL.
- [ ] **Step 3: Implement.** Zip with `ZipFileEncoder` from `archive`, downloading one file at a time to a temp directory that is always removed. Download: desktop `FilePicker.saveFile`, mobile the share sheet. Preview: images with `InteractiveViewer` over the signed URL, PDFs with `PdfPreview` from `printing`, left and right arrows move between files; other types open externally as today.
- [ ] **Step 4: Run** `flutter test test/features/drive` — expect PASS.
- [ ] **Step 5: Commit** `feat(drive): preview, download and zip`

### Task 12: Mobile layout and final check

**Files:**
- Modify: `presentation/drive_browser.dart`, `drive_items_view.dart`, `drive_rail.dart`
- Test: `test/features/drive/drive_page_test.dart`

- [ ] **Step 1: Write failing tests** at 420×900: the four views are reachable from a tab row; tapping a folder opens it and system back returns to the parent before leaving Drive; long-press selects and shows the selection bar; the + button offers New folder and Upload files only; no overflow exceptions.
- [ ] **Step 2: Run** — expect FAIL.
- [ ] **Step 3: Implement.** Single tap opens; menu as a bottom sheet; `PopScope` for folder back; pull to refresh.
- [ ] **Step 4: Run** `flutter test test/features/drive`, `flutter analyze`, and in `apps/api` `bun run test:unit && bun run verify` — expect PASS.
- [ ] **Step 5: Manual check** against a local API with the migration applied, on Windows: create nested folders, drag a folder in from Explorer, move, trash, restore, download a folder as zip, confirm files that existed before the migration are in My Drive.
- [ ] **Step 6: Commit** `feat(drive): mobile file manager`

## Release note

Deploy the API (with migration 0115) before shipping the new app. Installed apps keep working against the new API.
