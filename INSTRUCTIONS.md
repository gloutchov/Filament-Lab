# Filament Lab · User guide

A guide to the M1 Review build for archiving and importing prints.

[Installation](#1-installation) · [Archive](#2-archive) · [Import](#3-import) · [Backup and help](#4-backup-and-help)

## 1. Installation

The `0.1.0` Review build is for Apple Silicon and targets macOS 14. Check the ZIP against `SHA256SUMS.txt`, extract **Filament Lab Review.app**, and open it. The package is ad hoc signed and may trigger a Gatekeeper warning. Use only packages whose origin and hash you have verified. To remove the app, export a backup if needed, then move the app bundle to the Trash. The local archive stays in the separate Review container.

## 2. Archive

Use **New print** to create or choose a model. Enter the model title, one print attempt, and any photographs. Use **Known date** to indicate whether you know the date. Printer, material, maker, color, outcome, and settings are optional. For an old print, use just a title and photos and turn the date off. **Cancel** discards the draft.

From the model page you can add an attempt, edit a model or attempt, and archive entries from their action menus. Choose **Archived** to find and restore them. Search model and attempt text or filter by printer, material, and outcome. Change language and appearance in **Settings**.

## 3. Import

In **New print** or **Edit attempt**, choose **Import files…** in **Attachments**. Open an attachment to see its format, role, values, units, sources, and warnings. Confirm each attachment before saving. Extracted values stay in the attachment report. The **Manually entered settings** fields are filled in separately.

When values disagree for the same field and scope, check the sources and use **Manual correction** on the relevant observation. The original value and warning stay visible. Cura estimates remain estimates after confirmation. A 3MF project that has not been sliced can contain profiles with no time or consumption estimates.

Choose **Keep as an inert attachment** to preserve a file whose data cannot be confirmed. Remove unwanted attachments from the draft or cancel the import. Originals are copied to the archive, and identical bytes are stored once across attachments. Use **Add photos…** for image thumbnails in the attempt album.

## 4. Backup and help

Use **Backup** to export a `.filamentbackup` file to a private folder. To restore it, choose **Restore from backup…**, review the counts, and confirm the replacement. The app saves a copy of the previous archive before replacing it. The recovery copies named `before-restore-*.filamentbackup` are in the app data folder at **Library/Application Support/Filament Lab Review** inside the Review container.

Backups include records, original photos, attachments, and corrections. Backups made with the M1.1 Review build can be restored in the M1 Review build. If you need to return to M1.1, use an M1.1 archive or backup made before adding attachments. If a file is corrupt or unsupported, validation prevents restore. If the archive is already open, close any other instance. See the [security model](SECURITY_MODEL.md) and [roadmap](PLAN.md).
