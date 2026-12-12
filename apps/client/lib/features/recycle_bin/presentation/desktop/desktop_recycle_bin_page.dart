import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/recycle_bin/presentation/widgets/recycle_bin_list_view.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/utilities_page_title_bar.dart';
import 'package:flutter/material.dart';

class DesktopRecycleBinPage extends StatelessWidget {
  const DesktopRecycleBinPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(24, 24, 24, 0),
            child: UtilitiesPageTitleBar(
              currentRoute: AppRoutes.utilitiesRecycleBin,
            ),
          ),
          Expanded(child: RecycleBinListView()),
        ],
      ),
    );
  }
}
