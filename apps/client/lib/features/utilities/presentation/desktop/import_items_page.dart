import 'package:billing_baba/features/utilities/presentation/import_data_page.dart';
import 'package:flutter/material.dart';

class DesktopImportItemsPage extends StatelessWidget {
  const DesktopImportItemsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ImportDataPage(focus: ImportFocus.items);
  }
}
