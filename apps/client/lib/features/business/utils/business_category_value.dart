/// Canonical business category options aligned with Vyapar Edit Profile.
const List<String> kBusinessCategories = [
  'Accounting & CA',
  'Interior Designer',
  'Automobiles/ Auto parts',
  'Salon & Spa',
  'Liquor Store',
  'Book / Stationary store',
  'Construction Materials & Equipment',
  'Repairing/ Plumbing/ Electrician',
  'Chemicals & Fertilizers',
  'Computer Equipments & Softwares',
  'Digital Marketers',
  'Electrical & Electronics Equipments',
  'Fashion Accessory/ Cosmetics',
  'Tailoring/ Boutique',
  'Fruit And Vegetable',
  'Kirana/ General Merchant',
  'FMCG Products',
  'Dairy Farm Products/ Poultry',
  'Furniture',
  'Garment/ Fashion & Hosiery',
  'Jewellery & Gems',
  'Pharmacy/ Medical',
  'Hardware Store',
  'Industrial Machinery & Equipment',
  'Mobile & Accessories',
  'Nursery/ Plants',
  'Petroleum Bulk Stations & Terminals/ Petrol',
  'Restaurant/ Hotel',
  'Software Sellers',
  'Footwear',
  'Paper & Paper Products',
  'Sweet Shop/ Bakery',
  'Gifts & Toys',
  'Laundry/ Washing/ Dry clean',
  'Coaching & Training',
  'Renting & Leasing',
  'Fitness Center',
  'Oil & Gas',
  'Real Estate',
  'NGO & Charitable trust',
  'Tax, GST and Financial Consultant',
  'Tours & Travels',
  'Others',
];

/// Dropdown options including any stored value outside the canonical list.
List<String> businessCategoryDropdownItems(
  List<String> canonical,
  String? selected,
) {
  if (selected == null || selected.isEmpty || canonical.contains(selected)) {
    return canonical;
  }
  return [selected, ...canonical];
}
