import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../widgets/app_toast.dart';

class PhotoViewerScreen extends StatelessWidget {
  final String? localImagePath;
  final String? imageUrl;
  final String title;

  const PhotoViewerScreen({
    super.key,
    this.localImagePath,
    this.imageUrl,
    required this.title,
  });

  Future<void> _sharePhoto(BuildContext context) async {
    try {
      if (localImagePath != null && File(localImagePath!).existsSync()) {
        await SharePlus.instance.share(
          ShareParams(
            text: title,
            files: [XFile(localImagePath!)],
          ),
        );
      } else if (imageUrl != null && imageUrl!.isNotEmpty) {
        await SharePlus.instance.share(
          ShareParams(
            text: '$title: $imageUrl',
            subject: title,
          ),
        );
      } else {
        if (context.mounted) {
          AppToast.show(context, message: 'Không tìm thấy tệp ảnh để chia sẻ');
        }
      }
    } catch (e) {
      if (context.mounted) {
        AppToast.showError(context, 'Lỗi chia sẻ: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ImageProvider? imageProvider;
    if (localImagePath != null && File(localImagePath!).existsSync()) {
      imageProvider = FileImage(File(localImagePath!));
    } else if (imageUrl != null && imageUrl!.isNotEmpty) {
      imageProvider = NetworkImage(imageUrl!);
    }

    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: 0.95),
      body: SafeArea(
        child: Stack(
          children: [
            // Interactive viewer for pinch-to-zoom & pan
            Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: imageProvider != null
                    ? Image(
                        image: imageProvider,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.broken_image_rounded,
                          color: Colors.white54,
                          size: 64,
                        ),
                      )
                    : const Icon(
                        Icons.image_not_supported_rounded,
                        color: Colors.white54,
                        size: 64,
                      ),
              ),
            ),

            // Top action bar
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Close button
                  IconButton(
                    key: const Key('photo_viewer_close_button'),
                    icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                    padding: const EdgeInsets.all(12),
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () => Navigator.of(context).pop(),
                  ),

                  // Title
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),

                  // Share button
                  IconButton(
                    key: const Key('photo_viewer_share_button'),
                    icon: const Icon(Icons.share_rounded, color: Colors.white, size: 24),
                    padding: const EdgeInsets.all(12),
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () => _sharePhoto(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
