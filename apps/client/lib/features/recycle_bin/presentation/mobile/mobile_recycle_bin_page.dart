import 'package:billing_baba/features/recycle_bin/presentation/widgets/recycle_bin_list_view.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_app_bar.dart';
import 'package:flutter/material.dart';

class MobileRecycleBinPage extends StatelessWidget {
  const MobileRecycleBinPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      appBar: MobileAppBar(
        showBackButton: true,
        title: 'Recycle Bin',
        showBusinessHeader: false,
        showNotification: false,
      ),
      body: RecycleBinListView(padding: EdgeInsets.all(12)),
    );
  }
}
