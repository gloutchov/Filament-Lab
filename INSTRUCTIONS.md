# Filament Lab · User guide

A guide to the M2 Review build for archiving, importing, and writing about prints.

[Installation](#1-installation) · [Archive](#2-archive) · [Import](#3-import) · [Article and PDF](#4-article-and-pdf) · [AI drafting](#5-ai-drafting) · [Backup and help](#6-backup-and-help)

## 1. Installation

The `0.2.0` Review build is for Apple Silicon and targets macOS 14. Check the ZIP or DMG against `SHA256SUMS.txt`. Extract the app from the ZIP or copy it from the DMG to a folder of your choice, then open **Filament Lab Review.app**. The package is ad hoc signed and may trigger a Gatekeeper warning. Use only packages whose origin and hash you have verified. To remove the app, export a backup if needed, then move the app bundle to the Trash. The local archive stays in the separate Review container.

## 2. Archive

Use **New print** to create or choose a model. Enter the model title, one print attempt, and any photographs. Use **Known date** to indicate whether you know the date. Printer, material, maker, color, outcome, and settings are optional. For an old print, use just a title and photos and turn the date off. **Cancel** discards the draft.

From the model page you can add an attempt, edit a model or attempt, and archive entries from their action menus. Choose **Archived** to find and restore them. Search model and attempt text or filter by printer, material, and outcome. Change language and appearance in **Settings**.

## 3. Import

In **New print** or **Edit attempt**, choose **Import files…** in **Attachments**. Open an attachment to see its format, role, values, units, sources, and warnings. Confirm each attachment before saving. Extracted values stay in the attachment report. The **Manually entered settings** fields are filled in separately.

When values disagree for the same field and scope, check the sources and use **Manual correction** on the relevant observation. The original value and warning stay visible. Cura estimates remain estimates after confirmation. A 3MF project that has not been sliced can contain profiles with no time or consumption estimates.

Choose **Keep as an inert attachment** to preserve a file whose data cannot be confirmed. Remove unwanted attachments from the draft or cancel the import. Originals are copied to the archive, and identical bytes are stored once across attachments. Use **Add photos…** for image thumbnails in the attempt album.

## 4. Article and PDF

When you save a new attempt, **Article** opens. Reopen it from the attempt row. Edit the title and body, then use the toolbar for bold, italic, underline, font size, and alignment. To create a link, select text and enter an HTTP or HTTPS address. To remove it, leave the address blank. The editor pastes plain text.

Put the cursor in the body, open **Photos**, select a photo from the attempt, add a caption, and choose a position. To relocate it, position the cursor and use **Move to cursor**. To remove a photo from the article, select it in the body and press Delete. Before removing a photo used in an article from the archive, remove it from the article and save. In the PDF, photos occupy their own lines with side positioning and captions.

**Preview** shows the same document created by **Export PDF…**. The technical sheet at the end uses the current attempt and confirmed attachment observations. It distinguishes estimates, profiles, requested values, and corrections. To update it, edit the attempt and reopen the article. **Save** stores the draft. Closing with unsaved edits asks for confirmation.

## 5. AI drafting

1. Open **AI draft…**. The default provider is Ollama in text mode. Choose a local port and a model already on your Mac, such as `gemma3:4b` if available. Ollama must have cloud features disabled.
2. You can select photos while keeping the request text-only. The provider receives temporary IDs and captions. With **Send reduced copies of selected photos**, a vision-capable model also receives re-encoded JPEGs.
3. For historical context, enter verified titles and excerpts under **Sources**. Select **Include source titles and excerpts** and separately confirm sending the excerpts during review. Check claims and sources in the draft.
4. **Review request** shows the destination, model, text, and image copies that **Send and generate** will transmit. **Cancel** returns to configuration. **Load models…** makes a separate catalog request using only any configured credentials.
5. **Replace draft in the editor** copies the suggestion into the editor. You can discard or edit it and choose when to save the article.

| Provider | Text | Photos |
|---|---|---|
| Ollama | Local models already present | Vision-capable models |
| LM Studio, Unsloth Studio, Colibrì, Strata | Local models already loaded | Text and captions |
| OpenAI, Gemini, Claude | Optional remote request | Compatible models |
| Grok | Optional remote request | Text and captions |

For a remote provider, save your key to Keychain from the interface. Unsloth Studio requires an inference-only key. Configure the local service outside Filament Lab. **Load models…** shows compatible models listed by the service. If generation or vision fails, check your model and try with less text or fewer photos.

## 6. Backup and help

Use **Backup** to export a `.filamentbackup` file to a private folder. To restore it, choose **Restore from backup…**, review the counts, and confirm the replacement. The app saves a copy of the previous archive before replacing it. The recovery copies named `before-restore-*.filamentbackup` are in the app data folder at **Library/Application Support/Filament Lab Review** inside the Review container.

Backup v3 includes records, original photos, attachments, corrections, and articles. The M2 Review build can restore v1 and v2 backups. Before updating the Review build, keep a backup from the previous version in case you return to M1. If a file is corrupt or unsupported, validation prevents restore. If the archive is already open, close any other instance. See the [security model](SECURITY_MODEL.md) and [roadmap](PLAN.md).
