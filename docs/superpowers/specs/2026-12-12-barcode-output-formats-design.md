# Barcode generator: multiple output formats

**Why:** shops should be able to use whatever printer and stickers they already have, and every label must scan with nothing cut off.

## Goals

- Size picker on the desktop Barcode Generator: label rolls (50x25, 38x25 two across, 100x50), A4 sticker sheets (65, 48, 24 per sheet, and the existing 44), receipt rolls (58 mm, 80 mm), and a custom size (width, height, labels across, gap).
- Each label is laid out from its own size: bars as wide as space allows with a blank margin on both sides and whole printer dots per bar; text scales with the label.
- Too much content: text shrinks first, then lines drop from Line 4 upward, with a warning before printing. A code that cannot be scannable at that size is reported, not printed thin.
- Preview shows the true label shape and how many fit per page.
- A4 sheet options use their own margins and gaps.
- The last chosen size is remembered.

## Non-goals

- Mobile screen (it has no preview or generate today).
- Other symbologies (stays Code 128), other file types (stays PDF).
- Printer-language output (TSPL/ZPL) or picking a physical printer in the screen.

## Approaches

1. **One label renderer that fits itself to any size, with sizes described as data** (picked). Custom sizes work with no extra code.
2. A hand-tuned template per size. Best-looking presets, but custom sizes have nothing to use and each new size is new code.
3. Draw one 50x25 label and scale it. Least code, but bar widths stop matching printer dots and text becomes unreadable on small labels.

## Builder's calls

- Assume 203 dpi label and receipt printers.
- A4 sheet margins follow the common die-cut layouts; a shop's own sheets may differ.
