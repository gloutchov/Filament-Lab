# Filament Lab · User guide

A guide to Filament Lab 0.5.0 for archiving, importing, and writing about prints.

[Installation](#1-installation) · [Archive](#2-archive) · [Comparison](#comparing-attempts) · [Technical notebook](#technical-notebook) · [Import](#3-import) · [Article and PDF](#4-article-and-pdf) · [AI drafting and proofreading](#5-ai-drafting-and-proofreading) · [Blog and GitHub Pages](#6-blog-and-github-pages) · [Backup and help](#7-backup-and-help)

## 1. Installation

Filament Lab is for Apple Silicon and targets macOS 14. Check the ZIP or DMG against `SHA256SUMS.txt`. Extract **Filament Lab.app** from the ZIP or drag it to the **Applications** link in the DMG. The package is ad hoc signed and may trigger a Gatekeeper warning. Use packages whose origin and hash you have verified.

To upgrade from 0.3.0, which shipped as **Filament Lab Review.app**, quit the old app and open **Filament Lab.app**. The new bundle uses the identity and archive of the previous release. After checking your data, you can move the old bundle to the Trash. macOS may ask you to authorize the new build to read an existing Keychain entry. New **Review** builds use a separate profile. To remove the app, export a backup if needed and move the bundle to the Trash.

## 2. Archive

Use **New print** to create or choose a model. Enter the model title, one print attempt, and any photographs. Use **Known date** to indicate whether you know the date. Printer, material, maker, color, outcome, and settings are optional. For an old print, use just a title and photos and turn the date off. **Cancel** discards the draft.

From the model page you can add an attempt, edit a model or attempt, and archive entries from their action menus. Choose **Archived** to find and restore them. Search model and attempt text or filter by printer, material, and outcome. Change language and appearance in **Settings**.

The sidebar lists models from newest print to oldest, using the most recent attempt that matches the current view and filters. Models with the same date are listed alphabetically. Models with no matching dated attempt appear at the bottom.

To delete a model, open **Model actions → Delete model…**. The confirmation shows the model and the number of print attempts affected, including archived ones. The archive removes those attempts and their photos, attachment links, and articles. Source files and existing backups remain available. Use **Archive model** to hide a model temporarily. To remove an individual print, choose **Attempt actions → Delete attempt…**. Confirm to remove the attempt, its photos, attachment links, and article. Use **Archive attempt** to hide it temporarily.

### Comparing attempts

Open a model in the archive and choose **Compare attempts**. Archived attempts are included and labeled. The view initially shows up to three attempts, newest first, followed by any undated attempts. Use **Choose attempts** and **Reference** to change the columns and the baseline for differences. Scroll the grid vertically and horizontally. In the **Photos** row, use the arrows to browse the photos for each attempt.

In **Edit attempt → Comparison context**, enter a revision, part, plate, and print profile if you know them. The comparison filters use the first three fields. Choose **Unspecified** to show attempts where that field is blank. For manually entered duration and filament usage, choose **Measured** or **Entered estimate**. Historical entries with no recorded method are labeled as such. Open **Estimates from attachments** to see additional readings with their original values and units. Estimates for multiple plates or slots are listed separately. Duration is shown in minutes and filament usage in grams. A dash means the value is missing.

Differences are each column’s value minus the reference. Tolerances are 0.001 mm for layer height, 0.1 in the displayed units for speed, temperatures, and infill, one second for duration, and 0.01 g or currency units for filament usage and cost. Cells flag incompatible currencies, methods, or scopes. For duration, filament usage, and cost, the outcome and material also have to be known and match. The comparison describes the observed differences. Printers, materials, and print conditions can affect the outcome.

Open **Comparison note** and save your text. The app keeps one note per model and remembers the visible attempts and reference across restarts. To delete the note, clear its text, save, and confirm. Deleting an attempt removes its link and keeps the text. Deleting the model also removes the note. Backups include the comparison context and notes.

### Technical notebook

Open a model in the archive and choose **Technical notebook → Add attempt sources…**. Select the revisions you want to keep. **Wiki** groups successful attempts, problems, and comparisons. **Sources** shows each revision’s observations, print settings, and attachment metadata references. After an edit, add the new revision to make it searchable. **Check sources** updates the status of saved revisions, including archived or removed attempts.

In **Chat**, enter a question such as “How long did it take?” or “Summarize the attempts” and choose **Search**. Offline search reads the selected model’s active attempts, even with an empty wiki, and distinguishes measurements, estimates, and differing values. Open a citation to inspect that revision. With an enabled provider under **Settings → Local AI**, use **Local chat…** to ask the model to select relevant evidence. Review the request and model before confirming. After an edit, new searches use the current attempt revision. Previously added revisions remain available in wiki history, including those for archived or removed attempts. Questions are independent and stay in the window until it closes.

In **Notes**, write Markdown and link to supporting revisions. If you select a source that is missing from the wiki, **Save note and sources** also keeps that revision. **Export wiki…** creates a folder with the Markdown index, topic pages, notes, sources, and log. The log records dates, operations, and references to previously added revisions. Backups include the notebook. Deleting an attempt preserves its previously added revisions. After confirmation, deleting a model also removes its notebook.

## 3. Import

In **New print** or **Edit attempt**, choose **Import files…** in **Attachments**. Open an attachment to see its format, role, values, units, sources, and warnings. Confirm each attachment before saving. Extracted values stay in the attachment report.

In **New print**, compatible G-code and 3MF files prefill empty **Manually entered settings** fields when the value is unambiguous. If a field already has a different value, the confirmation shows the current and proposed values. Conflicting readings and multi-plate totals are left for manual entry. A Creality 3MF can have a geometry warning and still contain a readable slicer profile. Its profile settings still prefill the form. Prefilled values show where they came from. Estimates retain that label when seconds are converted to minutes.

As soon as an import finishes in **New print** or **Edit attempt**, the app also prefills printer, material, and color when the file declares them unambiguously. It suggests the day the original file was last modified and labels its source. You can change the date or mark it as unknown. If file dates disagree, the current field stays as it is. Replacing a value you already entered, including a date, requires confirmation.

When values disagree for the same field and scope, check the sources and use **Manual correction** on the relevant observation. The original value and warning stay visible. Cura estimates remain estimates after confirmation. A 3MF project that has not been sliced can contain profiles with no time or consumption estimates.

Choose **Keep as an inert attachment** to preserve a file whose data cannot be confirmed. Remove unwanted attachments from the draft or cancel the import. Originals are copied to the archive, and identical bytes are stored once across attachments. Use **Add photos…** for image thumbnails in the attempt album.

## 4. Article and PDF

When you save a new attempt, **Article** opens. Reopen it from the attempt row. Edit the title and body, then use the toolbar for bold, italic, underline, font size, and alignment. To create a link, select text and enter an HTTP or HTTPS address. To remove it, leave the address blank. The editor pastes plain text.

Put the cursor in the body, open **Photos**, select a photo from the attempt, add a caption, and choose a position. To relocate it, position the cursor and use **Move to cursor**. To remove a photo from the article, select it in the body and press Delete. Before removing a photo used in an article from the archive, remove it from the article and save. In preview and PDF, text wraps beside photos positioned on the left or right. Full-width photos and photos with captions too long for the side layout occupy their own lines.

By default, **Preview** and **Export PDF…** include the article's title, text, photos, and captions. To add a technical sheet at the end, open **PDF content**, turn on **Include print data**, and select the rows. You can show empty fields and choose which ones to include with a dash. There is one row per field under **Manually entered settings**. Values copied from a file retain their source label. Choices apply while the editor is open. **Save** stores the article draft. Closing with unsaved edits asks for confirmation.

## 5. AI drafting and proofreading

Open **Settings** from the app menu. Choose language and appearance in **General**. **Local AI** and **Cloud AI** have separate switches and start disabled. Each saves its own provider, model, and **Minimum words per article**. The initial minimum is 100. Type the number and press Return, or use the arrows next to the field. The word count applies to the body written by AI. **Review the request before sending** starts on and is configurable separately in each tab. Edit the instructions and text on the **Review request** screen. For proofreading, keep the JSON format and fragment IDs. Turn review off to show the send button and destination on the initial screen. Sending sources still requires separate consent.

In **Local AI**, choose the service and port. The model must already be available on your Mac. To use Ollama, keep its cloud features disabled. In **Cloud AI**, select a provider, save your API key to Keychain, then enter the model ID or use **Load models…**. The catalog is a separate request that uses the key without draft content. Unsloth Studio requires an inference-only key. OpenAI requires a model that supports structured responses through the Responses API.

- **AI draft…** uses the configured model. If both routes are ready, choose local or cloud. You can give context for the title, work, or character. **Sources** are optional and sending excerpts requires separate consent. Check the destination and choose **Send and generate**. The suggestion shows its word count and flags responses under the minimum. Insert photos in the editor. If you replace a draft with photos already in it, they move to the end of the body and keep their horizontal position and captions.
- **Proofread with AI**, next to the formatting controls, offers **Selected text only** and **Entire article body**. The panel shows the selected passage. Start proofreading with **Send and proofread**. While waiting, the panel shows **Proofreading…** and lets you cancel the request. Review the differences before applying them. Proofreading preserves formatting, paragraphs, photos, notes, and links. Edit captions and links in the editor. For very long articles, select one passage at a time.

Both actions send text only. You can discard any suggestion. Once applied, use **Save** to keep it with the attempt.

| Route | Providers |
|---|---|
| Local | Ollama, LM Studio, Unsloth Studio, Colibrì, Strata |
| Cloud | OpenAI, Gemini, Claude, Grok |

## 6. Blog and GitHub Pages

Open **Blog** from the archive toolbar. Check the articles to publish. The Blog offers one article per model and prefers the newest successful attempt with a saved article. If there are successful attempts, save an article on one of them to include the model. When the model has no successful attempts, the Blog offers the newest attempt with a saved article. **Year** filters by the suggested attempt’s print date. **Select all** applies to the visible articles and keeps selections from other years. Undated attempts are grouped under **Date unavailable**. Each selected article includes all the photos and captions already in its editor.

For each article you can enable **Include print data**. Available fields start checked. Uncheck the fields you want to omit. **Show empty fields** and **Show other readings** do the same for the extra fields. Readings display their format, kind, and scope when available. The Blog and PDF have independent selections.

With a partial selection, you can turn on **Include “What you missed…”**. The site adds a page listing the title and print date of each eligible article you omit. The page shows **Date unavailable** for attempts without a recorded date. Changing which posts are selected clears the checkbox so you can enable it for the new selection.

In **Settings → Blog**, save the **Blog name** and the HTTPS address of your official homepage. The home page shows the app logo to the left of the title and the home icon to the right when the address is configured. A blank name uses **Print journal** or **Diario di Stampa**, depending on the language. Each article has a link back to the home page. The home page features the article with the newest print date, shows a cover and excerpt for each post, and displays the post count in the footer.

Click **Preview** and review the content. Generation shows progress and can be cancelled. Generate a fresh preview after editing. Use **Export site…** to choose a folder name and destination. The suggested name is `Filament-Lab-Blog`. If a folder with that name already exists, choose another name or location to preserve the earlier export. Open `index.html` from disk and keep the other exported files beside it. JPEG covers are limited to 720 pixels on the longest side and 80 KiB. Article photos are limited to 1200 pixels and 256 KiB. Preview and export use disk space and work offline.

To publish, prepare a dedicated repository with an initialized branch. In GitHub Pages, choose **Deploy from a branch** and select the branch and `/docs`. For the first submission, use an absent or empty `docs` folder, or one containing only zero-byte `.gitkeep` and/or `.nojekyll` placeholders. An existing `CNAME` can stay if it matches the configured domain. For the `/` source, the same requirements apply to the entire Git tree. The app preserves files outside `/docs`. If the source contains external edits, review them before continuing. You can reuse the same source when the only change since the last publication is an update to the CNAME file for your custom domain.

In **Settings → GitHub Pages**, enter the user or organization, repository, branch, and folder. For **Repository**, you can enter its name, `owner/repository`, or its GitHub repository URL. The **User or organization** field is optional when the Repository field already specifies the owner. If you fill in both fields, the owners must match. **Blog → GitHub Pages** shows destination issues and token status separately. Save a GitHub token limited to that repository in Keychain, with **Contents** write and **Pages** read access. Requesting another build from the app also requires **Pages** write access. Return to **Blog → GitHub Pages**, choose **Check destination…**, review the URL, fingerprint, article and file counts, site size, and amount of content to upload. Confirm with **Publish**. GitHub Pages limits sites to 1 GB and also enforces file and tree limits. If the site exceeds a publishing limit, you can still export it locally. Publishing shows progress and can be cancelled. The site can be public even when the repository is private. Check what is visible in the photos and that you have the right to publish the contents.

If you use a custom domain, the `CNAME` file in the publishing source must match the domain under **GitHub → Settings → Pages**. The preflight shows whether the domain will be kept. The file is preserved when you publish a new edition.

If GitHub rejects a request, the window shows the operation and HTTP status. For 401, check that the token is active. For 403 or 404, check repository access and the permission shown for that operation. If the problem occurs while checking the build, check the history before publishing again.

The history shows status by commit. Use **Check status** for a pending build or unconfirmed submission. If a build failed and its commit is still current, use **Request another build…**. If the branch changes concurrently, check the destination again. History stays in the app’s local profile. Keep that installation or its history to update a source that it already manages.

## 7. Backup and help

Use **Backup** to export a `.filamentbackup` file to a private folder. To restore it, choose **Restore from backup…**, review the counts, and confirm the replacement. The app saves a copy of the previous archive before replacing it. The recovery copies named `before-restore-*.filamentbackup` are in the app data folder at **Library/Application Support/Filament Lab Review** inside your installation’s container.

Backup v5 includes records, original photos, attachments, corrections, articles, comparison notes, and technical notebooks. Filament Lab can restore v1 through v4 backups. To return to 0.4.0, use a v4 backup made before you opened the archive with 0.5.0. If a file is corrupt or unsupported, validation prevents restore. If the archive is already open, close any other instance. See the [security model](SECURITY_MODEL.md) and [roadmap](PLAN.md).
