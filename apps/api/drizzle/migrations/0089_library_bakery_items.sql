-- Master catalogue: Grocery / Bakery Items (bread, packaged cakes, croissants, cake & brownie mixes, cookies).
-- Products and MRPs taken from retailer listings (BigBasket etc.); retailer prices vary, so treat MRPs as indicative.
-- sale_price ~94% of MRP. GST: bread 0%, cakes/mixes/cookies 18% - verify per item.
INSERT INTO "library_items"
  ("industry", "category", "brand", "name", "mrp", "sale_price", "hsn_code", "tax_rate", "base_unit")
VALUES
  ('Grocery', 'Bakery Items', 'Britannia', 'Britannia Gobbles Fruity Fun Cake 90g', 22.5, 21.15, '1905', 18, 'pcs'),
  ('Grocery', 'Bakery Items', 'Britannia', 'Britannia Gobbles Choco Chill Cake 55g', 25, 23.5, '1905', 18, 'pcs'),
  ('Grocery', 'Bakery Items', 'Britannia', 'Britannia Gobbles Bar Cake Fruity Fun 30g', 15, 14.1, '1905', 18, 'pcs'),
  ('Grocery', 'Bakery Items', 'Britannia', 'Britannia Gobbles Marble Cake Choco Vanilla 110g', 27, 25.38, '1905', 18, 'pcs'),
  ('Grocery', 'Bakery Items', 'Britannia', 'Britannia Treat Vanilla Creme Croissant 48.5g', 20, 18.8, '1905', 18, 'pcs'),
  ('Grocery', 'Bakery Items', 'Bauli', 'Bauli Moonfils Croissant Vanilla Creme 45g', 20, 18.8, '1905', 18, 'pcs'),
  ('Grocery', 'Bakery Items', 'Bauli', 'Bauli Moonfils Croissant Choco Creme 45g', 20, 18.8, '1905', 18, 'pcs'),
  ('Grocery', 'Bakery Items', 'Bauli', 'Bauli Moonfils Vanilla 6 x 45g', 132, 124.08, '1905', 18, 'pkt'),
  ('Grocery', 'Bakery Items', 'Harvest Gold', 'Harvest Gold White Bread 700g', 60, 56.4, '1905', 0, 'pkt'),
  ('Grocery', 'Bakery Items', 'Harvest Gold', 'Harvest Gold Good Zero Atta Bread 400g', 60, 56.4, '1905', 0, 'pkt'),
  ('Grocery', 'Bakery Items', 'English Oven', 'English Oven Premium White Bread 700g', 60, 56.4, '1905', 0, 'pkt'),
  ('Grocery', 'Bakery Items', 'Modern', 'Modern Sandwich Supreme Bread 400g', 40, 37.6, '1905', 0, 'pkt'),
  ('Grocery', 'Bakery Items', 'Modern', 'Modern Multigrain Bread 400g', 50, 47, '1905', 0, 'pkt'),
  ('Grocery', 'Bakery Items', 'Betty Crocker', 'Betty Crocker Mug Treats Brownie Mix 264g', 250, 235, '1901', 18, 'pkt'),
  ('Grocery', 'Bakery Items', 'Betty Crocker', 'Betty Crocker Mug Treat Brownie Mix Egg Based 132g', 100, 94, '1901', 18, 'pkt'),
  ('Grocery', 'Bakery Items', 'Betty Crocker', 'Betty Crocker Triple Choco Brownie Mix 425g', 490, 460.6, '1901', 18, 'pkt'),
  ('Grocery', 'Bakery Items', 'Betty Crocker', 'Betty Crocker Cake Mix Choco Fudge Rich Chocolate 475g', 460, 432.4, '1901', 18, 'pkt'),
  ('Grocery', 'Bakery Items', 'Betty Crocker', 'Betty Crocker Super Moist Cake Mix French Vanilla 520g', 420, 394.8, '1901', 18, 'pkt'),
  ('Grocery', 'Bakery Items', 'Pillsbury', 'Pillsbury Rich Choco Oven Cake Mix 270g', 285, 267.9, '1901', 18, 'pkt'),
  ('Grocery', 'Bakery Items', 'Pillsbury', 'Pillsbury Vanilla Oven Cake Mix 225g', 285, 267.9, '1901', 18, 'pkt'),
  ('Grocery', 'Bakery Items', 'Pillsbury', 'Pillsbury Cooker Cake Vanilla Eggless 150g', 169, 158.86, '1901', 18, 'pkt'),
  ('Grocery', 'Bakery Items', 'Happy Happy', 'Happy Happy Choco-Chip Cookies 396g', 130, 122.2, '1905', 18, 'pkt')
ON CONFLICT ("industry", "category", "name") DO NOTHING;
