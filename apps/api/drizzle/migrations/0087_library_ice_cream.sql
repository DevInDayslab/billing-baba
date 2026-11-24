-- Master catalogue: Grocery / Ice Cream. Products and MRPs taken from retailer listings (BigBasket, StoreKing);
-- retailer prices vary, so treat MRPs as indicative. sale_price ~94% of MRP. GST 5% (HSN 2105, post-Sept-2025).
INSERT INTO "library_items"
  ("industry", "category", "brand", "name", "mrp", "sale_price", "hsn_code", "tax_rate", "base_unit")
VALUES
  ('Grocery', 'Ice Cream', 'Amul', 'Amul Real Ice Cream Vanilla Magic 1L Tub', 195, 183.3, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Amul', 'Amul Real Ice Cream Choco Chips 1L Tub', 230, 216.2, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Amul', 'Amul Real Ice Cream Chocolate Brownie 1L Tub', 210, 197.4, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Amul', 'Amul Real Ice Cream Choco Chips 500ml Tub', 120, 112.8, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Kwality Walls', 'Kwality Walls Cornetto Double Chocolate 105ml', 40, 37.6, '2105', 5, 'pcs'),
  ('Grocery', 'Ice Cream', 'Kwality Walls', 'Kwality Walls Cornetto Double Chocolate 4 x 105ml', 160, 150.4, '2105', 5, 'pkt'),
  ('Grocery', 'Ice Cream', 'Magnum', 'Magnum Almond Ice Cream Bar 62g', 70, 65.8, '2105', 5, 'pcs'),
  ('Grocery', 'Ice Cream', 'Magnum', 'Magnum Chocolate Truffle Ice Cream Bar 63g', 70, 65.8, '2105', 5, 'pcs'),
  ('Grocery', 'Ice Cream', 'Magnum', 'Magnum Classic Ice Cream Bar 59g', 60, 56.4, '2105', 5, 'pcs'),
  ('Grocery', 'Ice Cream', 'Vadilal', 'Vadilal Gourmet Natural Classic Malai Ice Cream 1L Tub', 320, 300.8, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Vadilal', 'Vadilal Gourmet Gulab Jamun Ice Cream 1L Tub', 300, 282, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Vadilal', 'Vadilal Gourmet Natural Alphonso Ice Cream 1L Tub', 280, 263.2, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Havmor', 'Havmor Italian Cassata Ice Cream Cake 500ml', 320, 300.8, '2105', 5, 'pcs'),
  ('Grocery', 'Ice Cream', 'Havmor', 'Havmor Taj Mahal Ice Cream 750ml Tub', 300, 282, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Havmor', 'Havmor Rajwadi Kulfi Falooda Ice Cream 750ml Tub', 300, 282, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Havmor', 'Havmor Chocolate Fantasy Ice Cream Cake 1L', 700, 658, '2105', 5, 'pcs'),
  ('Grocery', 'Ice Cream', 'Baskin Robbins', 'Baskin Robbins Classic Vanilla Ice Cream 700ml Tub', 425, 399.5, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Baskin Robbins', 'Baskin Robbins Dutch Chocolate Ice Cream 700ml Tub', 510, 479.4, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Baskin Robbins', 'Baskin Robbins Mississippi Mud Ice Cream 700ml Tub', 565, 531.1, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Dairy Day', 'Dairy Day American Nuts Ice Cream 500ml Tub', 160, 150.4, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Nandini', 'Nandini Chocolate Ice Cream 500ml Tub', 110, 103.4, '2105', 5, 'tub'),
  ('Grocery', 'Ice Cream', 'Nandini', 'Nandini Crunchy Orange Ice Cream 500ml Tub', 120, 112.8, '2105', 5, 'tub')
ON CONFLICT ("industry", "category", "name") DO NOTHING;
