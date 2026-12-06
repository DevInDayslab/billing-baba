import 'package:billing_baba/features/utilities/presentation/import_data_page.dart';
import 'package:flutter/material.dart';

class DesktopImportPartiesPage extends StatelessWidget {
  const DesktopImportPartiesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ImportDataPage(focus: ImportFocus.parties);
  }
}
