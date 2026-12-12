# Bulk Update Items: full column set

**Intent:** edit what Add Item can edit, for many items at once (Vyapar is the benchmark).

**Goals**
- Pricing adds: discount on MRP and on sale price (each with % / amount), wholesale price, wholesale tax mode, minimum wholesale qty, additional cess, online store price.
- Stock adds: rack capacity.
- Item Information adds: unit, subcategory, brand, short name, search keywords, description, online store description, user custom fields.
- Fixed column widths, horizontal scroll, checkbox + row number + item name pinned left.
- Fields switched off in Item Settings stay hidden. Services show only applicable fields.
- Keep filters, selection and "only changed cells are saved".

**Non-goals:** batches, serial numbers, images, suppliers, alternative items, raw materials, extra price tiers.

**Anti-goals:** a bulk save must never wipe data a cell did not change (custom fields, other price tiers).

**Approaches:** extend the existing grid (chosen: keeps its behaviour) vs. replace it with a spreadsheet component (rebuilds filters and selection, adds a dependency).

**Left to the builder:** column order and widths, file split of the current 2000-line panel.
