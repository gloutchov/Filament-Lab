# Filament Lab · User guide

A guide to the M1.1 Review build for manually recording prints.

[Installation](#1-installation) · [Archive](#2-archive) · [Backup and help](#3-backup-and-help)

## 1. Installation

The `0.1.0` Review build is for Apple Silicon and targets macOS 14. Check the ZIP against `SHA256SUMS.txt`, extract **Filament Lab Review.app**, and open it. The package is ad hoc signed and may trigger a Gatekeeper warning. Use only packages whose origin and hash you have verified. To remove the app, export a backup if needed, then move the app bundle to the Trash. The local archive stays in the separate Review container.

## 2. Archive

Use **New print** to create or choose a model. Enter the model title, one print attempt, and any photographs. Use **Known date** to indicate whether you know the date. Printer, material, maker, color, outcome, and settings are optional. For an old print, use just a title and photos and turn the date off. **Cancel** discards the draft.

From the model page you can add an attempt, edit a model or attempt, and archive entries from their action menus. Choose **Archived** to find and restore them. Search model and attempt text or filter by printer, material, and outcome. Change language and appearance in **Settings**.

## 3. Backup and help

Use **Backup** to export a `.filamentbackup` file to a private folder. To restore it, choose **Restore from backup…**, review the counts, and confirm the replacement. The app saves a copy of the previous archive before replacing it. The recovery copies named `before-restore-*.filamentbackup` are in the app data folder at **Library/Application Support/Filament Lab Review** inside the Review container.

Backups include original photos. If a file is corrupt or unsupported, validation prevents restore. If the archive is already open, close any other instance. Importing settings from print files is planned for M1.2. See the [security model](SECURITY_MODEL.md) and [roadmap](PLAN.md).
