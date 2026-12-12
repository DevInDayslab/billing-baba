# Barcode Output Formats Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Print barcode labels on A4 sheets, label rolls, receipt rolls and custom sizes, each label fitted to its size.

**Architecture:** Sizes are data (`BarcodeLabelLayout`). One pure function (`fitBarcodeLabel`) decides bar width, fonts and visible lines; the PDF builder and the on-screen preview both draw from its result.

**Tech Stack:** Flutter, Riverpod, `pdf` 3.11, `barcode` 2.2, `shared_preferences`. Run commands in `apps/client`.

**Spec:** `docs/superpowers/specs/2026-12-12-barcode-output-formats-design.md`

## Global Constraints

- Code 128, PDF output, desktop screen only.
- Label and receipt printers: 203 dpi, bars are a whole number of dots, never under 2 dots; A4: never under 0.25 mm.
- Quiet zone: 10 bar widths each side.
- Drop order: Line 4, 3, 2, 1, then Header.
- Default size stays A4 50x25 (44 per page). No commits unless the user asks.

## Review Focus

- Item code with non-ASCII characters: reported, no crash (Task 2).
- Corrupt or unknown saved size: falls back to default (Task 1).
- Custom size wider than A4 or zero: rejected (Task 1).
- Very long header or line: shrinks to width, never overflows (Task 3).
- Size changed before the saved one loads: the user's choice wins (Task 4).

---

### Task 1: Sizes as data
**Files:** Create `lib/features/utilities/models/barcode_label_layout.dart`; modify `models/barcode_label_entry.dart` (remove both enums, export new file). Test `test/features/utilities/barcode_label_layout_test.dart`.

**Produces:** `enum BarcodeMedia {a4Sheet, labelRoll, receiptRoll}`; `BarcodeLabelLayout` with `id, media, widthMm, heightMm, across, down, gapXMm, gapYMm, marginLeftMm, marginTopMm, name, label, printerLabel, pageFormat, labelsPerPage, leftMm(col), topMm(row)`, `static presets, defaultLayout`, `static BarcodeLabelLayout? custom({widthMm, heightMm, across, gapMm})`, `String encode()`, `static decode(String?)`.

- [ ] Test: per-page counts 44/65/48/24; every A4 preset inside 210x297; roll 38x25 page is 78x25 mm; receipt 58 page 58 wide, label 48; custom rejects width 0 and 2x150; encode/decode round trip; decode junk gives default.
- [ ] Implement, run.

### Task 2: Fit a label
**Files:** Create `application/barcode_label_fit.dart`. Test `barcode_label_fit_test.dart`.

**Produces:** `BarcodeLabelFit fitBarcodeLabel({required BarcodeLabelEntry entry, required BarcodeLabelLayout layout})` with `header, lines, droppedLines, showBarcode, moduleWidthMm, barWidth, barHeight, padding, headerFontSize, codeFontSize, lineFontSize, problem` (lengths in points).

- [ ] Test: 13 digits fits 50x25 and 38x25; thermal module is a multiple of 25.4/203; 60-char code on 38x25 has a problem; non-ASCII code has a problem; four lines + header on 38x21 drops from Line 4; content height never exceeds label height on every preset; bigger label gets bigger fonts.
- [ ] Implement, run.

### Task 3: PDF builder
**Files:** Rewrite `application/barcode_label_pdf_builder.dart`; delete `barcode_label_sheet_layout.dart` and its test.

**Produces:** `build({entries, layout})` unchanged signature; throws `BarcodeLabelFitException` when a fit has a problem.

- [ ] Test: every preset builds; page count (45 labels on 44-up = 2, 3 on roll = 3); long header builds; bad code throws.
- [ ] Implement, run.

### Task 4: Remember size
**Files:** Modify `application/barcode_generator_provider.dart`. Test `barcode_generator_provider_test.dart`.

- [ ] Test: saved size restored; `setLayout` persists; early `setLayout` not overwritten.
- [ ] Implement with key `barcode_label_layout`; remove `printer` state. Run.

### Task 5: Screen
**Files:** Create `presentation/desktop/widgets/barcode_size_selector.dart`; rewrite `barcode_label_preview.dart`; modify `barcode_generator_content.dart`. Test `barcode_generator_content_test.dart`.

- [ ] Test: picking a size changes the header and "per page" text; custom dialog applies; preview aspect ratio equals label's.
- [ ] Implement: grouped size menu; preview from `fitBarcodeLabel`; problem blocks Preview/Generate with a message; dropped lines ask to confirm; print profile uses `layout.pageFormat`.
- [ ] `flutter analyze` on utilities, all utilities tests, render sample PDFs and look at them.
