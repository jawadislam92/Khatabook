import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:printing/printing.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/load_error.dart';
import '../../l10n/app_localizations.dart';
import 'kharcha_models.dart';
import 'kharcha_repository.dart';

/// Largest file the receipts bucket takes.
const receiptMaxBytes = 5 * 1024 * 1024;

/// Asks camera, photo or PDF, then returns the picked file. Photos are shrunk
/// on the phone so a receipt is about 200 KB. Null when nothing was picked.
Future<ReceiptFile?> pickReceipt(BuildContext context) async {
  final l = AppLocalizations.of(context);
  final how = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            key: const Key('receipt-camera'),
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(l.receiptCamera),
            onTap: () => Navigator.pop(ctx, 'camera'),
          ),
          ListTile(
            key: const Key('receipt-gallery'),
            leading: const Icon(Icons.photo_outlined),
            title: Text(l.receiptGallery),
            onTap: () => Navigator.pop(ctx, 'gallery'),
          ),
          ListTile(
            key: const Key('receipt-pdf'),
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: Text(l.receiptPdf),
            onTap: () => Navigator.pop(ctx, 'pdf'),
          ),
        ],
      ),
    ),
  );
  if (how == null) return null;
  ReceiptFile? file;
  if (how == 'pdf') {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      withData: true,
    );
    final f = res?.files.firstOrNull;
    if (f?.bytes != null) file = ReceiptFile(bytes: f!.bytes!, name: f.name);
  } else {
    final x = await ImagePicker().pickImage(
      source: how == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 70,
    );
    if (x != null) {
      file = ReceiptFile(bytes: await x.readAsBytes(), name: 'receipt.jpg');
    }
  }
  if (file != null && file.bytes.length > receiptMaxBytes) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.receiptTooBig)));
    }
    return null;
  }
  return file;
}

/// The picked file before saving: a small picture or a PDF line, with remove.
class ReceiptChip extends StatelessWidget {
  const ReceiptChip({super.key, required this.file, required this.onRemove});
  final ReceiptFile file;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('receipt-picked'),
      padding: const EdgeInsets.all(Tokens.s2),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(Tokens.radius),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: file.isPdf
                ? Container(
                    width: 56,
                    height: 56,
                    color: scheme.errorContainer,
                    child: Icon(
                      Icons.picture_as_pdf,
                      color: scheme.onErrorContainer,
                    ),
                  )
                : Image.memory(
                    Uint8List.fromList(file.bytes),
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                  ),
          ),
          const SizedBox(width: Tokens.s3),
          Expanded(
            child: Text(
              file.isPdf ? file.name : l.receiptTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(onPressed: onRemove, child: Text(l.remove)),
        ],
      ),
    );
  }
}

/// Opens an attached invoice: a zoomable picture or the PDF pages.
Future<void> openReceipt(BuildContext context, Kharcha k) =>
    openReceiptPath(context, k.receiptPath!, k.item);

/// Opens any stored invoice: a house row's or a person entry's.
Future<void> openReceiptPath(BuildContext context, String path, String title) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReceiptViewer(path: path, title: title),
      ),
    );

final _receiptBytesProvider = FutureProvider.autoDispose
    .family<Uint8List, String>(
      (ref, path) => ref.watch(kharchaRepositoryProvider).receiptBytes(path),
    );

class ReceiptViewer extends ConsumerWidget {
  const ReceiptViewer({super.key, required this.path, required this.title});
  final String path;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final load = ref.watch(_receiptBytesProvider(path));
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: load.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => LoadError(
          onRetry: () => ref.invalidate(_receiptBytesProvider(path)),
        ),
        data: (bytes) => path.toLowerCase().endsWith('.pdf')
            ? PdfPreview(
                build: (_) async => bytes,
                canChangeOrientation: false,
                canChangePageFormat: false,
                canDebug: false,
                pdfFileName: '${l.receiptTitle}.pdf',
              )
            : InteractiveViewer(
                maxScale: 5,
                child: Center(child: Image.memory(bytes)),
              ),
      ),
    );
  }
}
