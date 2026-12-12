import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/drive/application/drive_upload_queue.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Progress of uploads, bottom right as in Google Drive.
class DriveUploadPanel extends StatefulWidget {
  const DriveUploadPanel({required this.queue, super.key});

  final DriveUploadQueue queue;

  @override
  State<DriveUploadPanel> createState() => _DriveUploadPanelState();
}

class _DriveUploadPanelState extends State<DriveUploadPanel> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.queue,
      builder: (context, _) {
        final jobs = widget.queue.jobs;
        if (jobs.isEmpty) return const SizedBox.shrink();
        final done = jobs.where((j) => j.status == UploadStatus.done).length;
        final failed = jobs
            .where((j) => j.status == UploadStatus.failed)
            .length;
        final title = widget.queue.busy
            ? 'Uploading $done of ${jobs.length}'
            : failed > 0
            ? '$done uploaded, $failed failed'
            : '$done uploaded';
        return Card(
          elevation: 6,
          color: AppColors.surface,
          margin: EdgeInsets.zero,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340, maxHeight: 320),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  dense: true,
                  title: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: _open ? 'Collapse' : 'Expand',
                        icon: Icon(
                          _open
                              ? LucideIcons.chevronDown
                              : LucideIcons.chevronUp,
                          size: 18,
                        ),
                        onPressed: () => setState(() => _open = !_open),
                      ),
                      if (!widget.queue.busy)
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(LucideIcons.x, size: 18),
                          onPressed: widget.queue.clearFinished,
                        ),
                    ],
                  ),
                ),
                if (_open)
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: jobs.length,
                      itemBuilder: (_, i) => _job(jobs[i]),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _job(UploadJob job) => ListTile(
    dense: true,
    title: Text(job.name, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: switch (job.status) {
      UploadStatus.uploading => LinearProgressIndicator(
        value: job.progress > 0 ? job.progress : null,
      ),
      UploadStatus.failed => Text(
        job.error ?? 'Failed',
        style: const TextStyle(color: AppColors.danger),
      ),
      UploadStatus.queued => const Text('Waiting'),
      UploadStatus.done => const Text('Uploaded'),
      UploadStatus.cancelled => const Text('Cancelled'),
    },
    trailing:
        job.status == UploadStatus.queued ||
            job.status == UploadStatus.uploading
        ? IconButton(
            tooltip: 'Cancel upload',
            icon: const Icon(LucideIcons.circleX, size: 18),
            onPressed: () => widget.queue.cancel(job),
          )
        : null,
  );
}
