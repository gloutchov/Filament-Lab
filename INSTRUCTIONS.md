# Filament Lab · User guide

A guide to Filament Lab 0.11.1 for archiving, importing, and writing about prints.

[Installation](#1-installation) · [Archive](#2-archive) · [Comparison](#comparing-attempts) · [3D memory and chat](#3d-memory-and-chat) · [Import](#3-import) · [Article and PDF](#4-article-and-pdf) · [AI drafting and proofreading](#5-ai-drafting-and-proofreading) · [Blog and GitHub Pages](#6-blog-and-github-pages) · [Backup and help](#7-backup-and-help)

## 1. Installation

Filament Lab is for Apple Silicon and targets macOS 14. Check the ZIP or DMG against `SHA256SUMS.txt`. Extract **Filament Lab.app** from the ZIP or drag it to the **Applications** link in the DMG. The package is ad hoc signed and may trigger a Gatekeeper warning. Use packages whose origin and hash you have verified.

To upgrade from 0.3.0, which shipped as **Filament Lab Review.app**, quit the old app and open **Filament Lab.app**. The new bundle uses the identity and archive of the previous release. After checking your data, you can move the old bundle to the Trash. macOS may ask you to authorize the new build to read an existing Keychain entry. New **Review** builds use a separate profile. To remove the app, export a backup if needed and move the bundle to the Trash.

## 2. Archive

Use **New print** to create or choose a model. Enter the model title, one print attempt, and any photographs. Use **Known date** to indicate whether you know the date. Printer, material, maker, color, outcome, and settings are optional. For an old print, use just a title and photos and turn the date off. **Cancel** discards the draft.

From the model page you can add an attempt, edit a model or attempt, and archive entries from their action menus. Choose **Archived** to find and restore them. Search model and attempt text or filter by printer, material, and outcome. Change language and appearance in **Settings**.

In the sidebar, choose **Active**, **Archived**, or **All** above **Search archive**. Use **⌘F** to focus the field and **Esc** to clear it while editing.

The sidebar lists models from newest print to oldest, using the most recent attempt that matches the current view and filters. Models with the same date are listed alphabetically. Models with no matching dated attempt appear at the bottom.

To delete a model, open **Model actions → Delete model…**. The confirmation shows the model and the number of print attempts affected, including archived ones. The archive removes those attempts and their photos, attachment links, and articles. Source files and existing backups remain available. Use **Archive model** to hide a model temporarily. To remove an individual print, choose **Attempt actions → Delete attempt…**. Confirm to remove the attempt, its photos, attachment links, and article. Use **Archive attempt** to hide it temporarily.

### Archive location

Open **Settings → General** to see the active archive folder. The first launch uses the default location in **Application Support**. Close editing or export windows, click **Choose Folder…**, and select a folder on a local volume, such as an APFS-formatted external drive.

After you click **Move Archive**, the app creates a dedicated subfolder with the database, photos, attachments, articles, and blog receipts. Once verification completes, new changes are saved in the selected location. The previous archive and its existing recovery backups stay in the original location. If the subfolder already exists, choose another folder. You can cancel copying before the new location becomes active.

If the volume becomes unavailable, reconnect it and click **Try again**. If macOS needs a renewed grant, click **Grant access again…** and select the parent folder of the archive shown in General settings.

### Comparing attempts

Open a model in the archive and choose **Compare attempts**. Archived attempts are included and labeled. The view initially shows up to three attempts, newest first, followed by any undated attempts. Use **Choose attempts** and **Reference** to change the columns and the baseline for differences. Scroll the grid vertically and horizontally. In the **Photos** row, use the arrows to browse the photos for each attempt.

In **Edit attempt → Comparison context**, enter a revision, part, plate, and print profile if you know them. The comparison filters use the first three fields. Choose **Unspecified** to show attempts where that field is blank. For manually entered duration and filament usage, choose **Measured** or **Entered estimate**. Historical entries with no recorded method are labeled as such. Open **Estimates from attachments** to see additional readings with their original values and units. Estimates for multiple plates or slots are listed separately. Duration is shown in minutes and filament usage in grams. A dash means the value is missing.

Differences are each column’s value minus the reference. Tolerances are 0.001 mm for layer height, 0.1 in the displayed units for speed, temperatures, and infill, one second for duration, and 0.01 g or currency units for filament usage and cost. Cells flag incompatible currencies, methods, or scopes. For duration, filament usage, and cost, the outcome and material also have to be known and match. The comparison describes the observed differences. Printers, materials, and print conditions can affect the outcome.

Open **Comparison note** and save your text. The app keeps one note per model and remembers the visible attempts and reference across restarts. To delete the note, clear its text, save, and confirm. Deleting an attempt removes its link and keeps the text. Deleting the model also removes the note. Backups include the comparison context and notes.

### 3D memory and chat

The wiki uses the print archive, including article text, tags, entered settings, and readings extracted from files. Saved changes appear the next time you open the map or ask a question. Open **3D memory** with the button before the globe. The map shows the entire archive, even when a print is selected. Each attempt has its own point. Drag to rotate and use the scroll wheel to zoom around the center of the view.

Click a node or find it with **Search the map** to isolate its direct connections. In the right sidebar, find and choose a tag from the selected attempt. Click a related print to focus its node. **Open print** opens that attempt in the archive. **Reset map** restores the full view and resets rotation and zoom.

Open **AI chat** from the button beside the left sidebar control. With an enabled model under **Settings → Local AI**, ask a question such as “How long did the bracket take?” or “Why did I choose that subject?”. The model writes a reply using retrieved evidence, and references open the supporting attempts. **New chat** searches the entire archive. After an answer with references, follow-up questions search prints related to that conversation. Conversations stay available while the app is open.

## 3. Import

In **New print** or **Edit attempt**, choose **Import files…** in **Attachments**. Open an attachment to see its format, role, values, units, sources, and warnings. Confirm each attachment before saving. Extracted values stay in the attachment report.

In **New print**, compatible G-code and 3MF files prefill empty **Manually entered settings** fields when the value is unambiguous. If a field already has a different value, the confirmation shows the current and proposed values. Conflicting readings and multi-plate totals are left for manual entry. A Creality 3MF can have a geometry warning and still contain a readable slicer profile. Its profile settings still prefill the form. Prefilled values show where they came from. Estimates retain that label when seconds are converted to minutes.

As soon as an import finishes in **New print** or **Edit attempt**, the app also prefills printer, material, and color when the file declares them unambiguously. It suggests the day the original file was last modified and labels its source. You can change the date or mark it as unknown. If file dates disagree, the current field stays as it is. Replacing a value you already entered, including a date, requires confirmation.

When values disagree for the same field and scope, check the sources and use **Manual correction** on the relevant observation. The original value and warning stay visible. Cura estimates remain estimates after confirmation. A 3MF project that has not been sliced can contain profiles with no time or consumption estimates.

Choose **Keep as an inert attachment** to preserve a file whose data cannot be confirmed. Remove unwanted attachments from the draft or cancel the import. Originals are copied to the archive, and identical bytes are stored once across attachments. Use **Add photos…** for image thumbnails in the attempt album.

### 3D attachment preview

Expand a saved attempt and then an STL, OBJ, or GLB attachment. Choose **3D preview**. Drag to rotate the model, scroll to zoom, and use **Reset view** to restore the initial view. The right sidebar shows the X, Y, and Z dimensions and mesh checks. You can cancel the operation.

GLB files use meters as defined by the format. For STL and OBJ, choose the unit used to export the file. Until then, dimensions are shown in file units. Once the source unit is known, dimensions are displayed in millimeters and volume in cubic millimeters.

Volume estimates the space enclosed by a single closed surface with consistent edges. The topology check looks for open edges, edges shared by more than two faces, inconsistent winding, and degenerate faces. Self-intersections are not checked. The estimate describes the model surface. Check the print attempt for infill, supports, and actual material consumption. For large files, the application may show only the preview, dimensions, and face count.

The preview supports binary and ASCII STL, polygonal OBJ surfaces, and static GLB 2.0 scenes with embedded triangles. Materials and textures are ignored. Skinning, morph targets, compressed meshes, and external geometry buffers may make a file incompatible. 3MF and G-code continue to expose their import metadata.

### Downloading original files

Expand a saved attempt, including an archived one. Open the attachment and choose **Download original…** next to **3D preview** when available. For a photo, use the download arrow below its thumbnail. In the macOS picker, choose a folder and click **Save here**.

The copy preserves the filename and exact bytes, including embedded photo metadata. For photos whose filename is unavailable, the app uses a generic name with the extension for their format. If the name is already in use, the copy gets a number, such as `model (2).stl`. The confirmation shows the saved name. While copying a large attachment, you can choose **Cancel download**.

## 4. Article and PDF

When you save a new attempt, **Article** opens. Reopen it from the attempt row. Edit the title and body, then use the toolbar for bold, italic, underline, font size, and alignment. To create a link, select text and enter an HTTP or HTTPS address. To remove it, leave the address blank. The editor pastes plain text.

Put the cursor in the body, open **Photos**, select a photo from the attempt, add a caption, and choose a position. To relocate it, position the cursor and use **Move to cursor**. To remove a photo from the article, select it in the body and press Delete. Before removing a photo used in an article from the archive, remove it from the article and save. In preview and PDF, text wraps beside photos positioned on the left or right. Full-width photos and photos with captions too long for the side layout occupy their own lines.

By default, **Preview** and **Export PDF…** include the article's title, text, photos, and captions. To add a technical sheet at the end, open **PDF content**, turn on **Include print data**, and select the rows. You can show empty fields and choose which ones to include with a dash. There is one row per field under **Manually entered settings**. Values copied from a file retain their source label. Choices apply while the editor is open. **Save** stores the article draft. Closing with unsaved edits asks for confirmation.

## 5. AI drafting and proofreading

Open **Settings** from the app menu. Choose language and appearance in **General**. **Local AI** and **Remote AI** start disabled. Each saves its own provider, model, and **Target words per article**. Local AI offers optional review for editorial requests. Review and approve each request that shares content with Remote AI. For proofreading, keep the JSON format and fragment IDs. Sending editorial sources also requires specific consent.

Turn on **Generate tags automatically** in either tab. Type `#bracket` in the article body to add a manual tag. Tags remain visible in the editor and are hidden from the blog and its preview. With automatic tagging enabled, saving an untagged article asks the local model for suggestions you can select. With a remote provider, review the title and excerpt and approve the request. At launch, the app offers to tag existing articles individually. You can skip an article or the rest of the queue. If both tagging providers are available, the app gives priority to the local one.

Under **Remote AI**, **Allow sending information online** starts off. Enable it for the remote model catalog, online AI requests, and GitHub Pages operations. Blog preview and offline export, the map, and local AI work with online sending disabled.

In **Local AI**, choose the service and port. The model must already be available on your Mac. To use Ollama, keep its cloud features disabled. In **Remote AI**, select a provider, save your API key to Keychain, then enter the model ID or use **Load models…**. The catalog is a separate request that uses the key without draft content. Unsloth Studio requires an inference-only key. OpenAI requires a model that supports structured responses through the Responses API.

- **AI draft…** uses the configured model to write about the depicted subject in a friendly, conversational tone. A post about the Enterprise can describe **Star Trek** and the starship. The prompt excludes the printing process, settings, and judgments about the result. If both routes are ready, choose local or cloud. Use **Subject context** to identify the work, character, or version. **Sources** are optional and sending excerpts requires separate consent. Check the destination and choose **Send and generate**. The suggestion shows its word count against the target and may be shorter when there is little reliable information. Insert photos in the editor. If you replace a draft with photos already in it, they move to the end of the body and keep their horizontal position and captions.
- **Proofread with AI**, next to the formatting controls, offers **Selected text only** and **Entire article body**. The panel shows the selected passage. Start proofreading with **Send and proofread**. While waiting, the panel shows **Proofreading…** and lets you cancel the request. Review the differences before applying them. Proofreading preserves formatting, paragraphs, photos, notes, and links. Edit captions and links in the editor. For very long articles, select one passage at a time.

Both actions send text only. You can discard any suggestion. Once applied, use **Save** to keep it with the attempt.

| Route | Providers |
|---|---|
| Local | Ollama, LM Studio, Unsloth Studio, Colibrì, Strata |
| Cloud | OpenAI, Gemini, Claude, Grok |

## 6. Blog and GitHub Pages

Drag the window edges or corners to adjust the width and height of **Blog**. Your selections and preview remain available while you resize it.

Open **Blog** from the archive toolbar. Check the articles to publish. The Blog offers one article per model and prefers the newest successful attempt with a saved article. If there are successful attempts, save an article on one of them to include the model. When the model has no successful attempts, the Blog offers the newest attempt with a saved article. **Year** filters by the suggested attempt’s print date. **Select all** applies to the visible articles and keeps selections from other years. Undated attempts are grouped under **Date unavailable**. Each selected article includes all the photos and captions already in its editor.

To include the technical sheet for every article, turn on **Print data for all posts**, before or after **Select all**. This applies to newly selected posts too and does not depend on the focused post. For each article you can still enable or disable **Include print data**. The two categories, **Print attempt** (date, printer, material, maker, color, outcome) and **Manually entered settings**, show only the values available for that attempt. Missing data is never borrowed from another post. Available fields start checked. Uncheck the fields you want to omit. **Show empty fields** and **Show other readings** do the same for the extra fields. Readings display their format, kind, and scope when available. The Blog and PDF have independent selections.

With a partial selection, you can turn on **Include “What you missed…”**. The site adds a page listing the title and print date of each eligible article you omit. The page shows **Date unavailable** for attempts without a recorded date. Changing which posts are selected clears the checkbox so you can enable it for the new selection.

In **Settings → Blog**, save the **Blog name** and the HTTPS address of your official homepage. The home page shows the app logo to the left of the title and the home icon to the right when the address is configured. A blank name uses **Print journal** or **Diario di Stampa**, depending on the language. Each article has a link back to the home page. The home page features the article with the newest print date, shows a cover and excerpt for each post, and displays the post count in the footer.

The theme takes cues from technical drafting grids and adapts its columns to the screen width. Photos, captions, and the technical sheet each have a place in the article. The site uses system fonts and follows the visitor’s light or dark preference.

Click **Preview** and review the content. Generation shows progress and can be cancelled. Generate a fresh preview after editing. Use **Export site…** to choose a folder name and destination. The suggested name is `Filament-Lab-Blog`. If a folder with that name already exists, choose another name or location to preserve the earlier export. Open `index.html` from disk and keep the other exported files beside it. JPEG covers are limited to 720 pixels on the longest side and 80 KiB. Article photos are limited to 1200 pixels and 256 KiB. Preview and export use disk space and work offline.

When a selected model has multiple articles, **Include previous attempts** adds pages for its earlier saved articles. The newest article appears on the homepage and links to the others. Check the content and links in the preview before approving the edition.

To publish, prepare a dedicated repository with an initialized branch. In GitHub Pages, choose **Deploy from a branch** and select the branch and `/docs`. For the first submission, use an absent or empty `docs` folder, or one containing only zero-byte `.gitkeep` and/or `.nojekyll` placeholders. An existing `CNAME` can stay if it matches the configured domain. For the `/` source, the same requirements apply to the entire Git tree. The app preserves files outside `/docs`. If the source contains external edits, review them before continuing. You can reuse the same source when the only change since the last publication is an update to the CNAME file for your custom domain.

In **Settings → GitHub Pages**, enter the user or organization, repository, branch, and folder. For **Repository**, you can enter its name, `owner/repository`, or its GitHub repository URL. If the repository field includes the owner, you can leave **User or organization** blank. If you enter both, the owners must match. Save a GitHub token limited to that repository in Keychain, with **Contents** write and **Pages** read access. Requesting another build from the app also requires **Pages** write access.

After generating the preview, open **Blog → GitHub Pages**. Review the blog title, post count, generated file count, size in MB, and scrollable list of post titles. Articles from earlier attempts count when included as pages. Titles mentioned only on the “What you missed…” page are excluded from the post count. Click **Publish** to confirm replacement of the site. The app verifies the edition and configured destination, then uploads if the checks pass. You can cancel while it is in progress. If you exceed GitHub Pages’ site, file, or tree limits, you can still export locally. The site can be public even when the repository is private. Check what is visible in the photos and that you have the right to publish the contents.

If you use a custom domain, the `CNAME` file in the publishing source must match the domain under **GitHub → Settings → Pages**. The app verifies and preserves the existing file when you publish a new edition.

If GitHub rejects a request, the window shows the operation and HTTP status. For 401, check that the token is active. For 403 or 404, check repository access and the permission shown for that operation. If the problem occurs while checking the build, use **Check status** before publishing again.

The dialog shows the latest submission status for the edition in preview. To check the latest submission to the configured destination, open **GitHub Pages** from Blog before generating a preview. Use **Check status** for a pending build or unconfirmed submission. If a build failed and its commit is still current, use **Request another build…**. The app keeps receipts in its local profile to identify a previously managed source and verify the build.

## 7. Backup and help

Use **Backup** to select a private folder: the app exports a dated `.filamentbackup` file. To restore it, choose **Restore from backup…**, review the counts, and confirm the replacement. The app saves a copy of the previous archive before replacing it. Recovery copies named `before-restore-*.filamentbackup` are created in the active archive folder shown in **Settings → General**.

Backup v6 includes records, original photos, attachments, corrections, articles, comparison notes, and technical notebooks. Media is written incrementally to disk; the previous aggregate 320 MiB ceiling no longer limits archiving or export. An existing backup is never overwritten. Per-file and metadata limits remain. Sufficient disk space is required for the backup and private temporary verification copy. Restore verifies the manifest, hashes, sizes and relationships before confirmation, creates a v6 recovery copy, and uses a transaction. Large archives may take time to verify. Photos pending in the SwiftData restore transaction can use memory; originals are not accumulated in RAM.

The app accepts legacy v1 through v5 backups within the legacy limit, and new v6 backups. Earlier versions cannot read v6, so keep a previous backup before upgrading. If a file is corrupt or unsupported, validation prevents restore. If the archive is already open, close any other instance. See the [security model](SECURITY_MODEL.md) and [roadmap](PLAN.md).
