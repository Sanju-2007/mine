import 'dart:async';
import 'dart:html' as html;
import 'attachment_picker.dart';

AttachmentPicker getAttachmentPicker() => WebAttachmentPicker();

class WebAttachmentPicker implements AttachmentPicker {
  @override
  Future<String?> pickImageAsDataUrl() {
    final completer = Completer<String?>();
    try {
      final uploadInput = html.FileUploadInputElement();
      uploadInput.accept = 'image/*';
      uploadInput.click();

      uploadInput.onChange.listen((e) {
        final files = uploadInput.files;
        if (files != null && files.isNotEmpty) {
          final file = files[0];
          final reader = html.FileReader();
          reader.readAsDataUrl(file);
          reader.onLoadEnd.listen((e) {
            completer.complete(reader.result as String?);
          });
        } else {
          completer.complete(null);
        }
      });
    } catch (_) {
      completer.complete(null);
    }
    return completer.future;
  }
}
