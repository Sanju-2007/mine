import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'attachment_picker.dart';

AttachmentPicker getAttachmentPicker() => MobileAttachmentPicker();

class MobileAttachmentPicker implements AttachmentPicker {
  @override
  Future<String?> pickImageAsDataUrl() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );
      if (result != null && result.files.single.path != null) {
        final file = File(result.files.single.path!);
        final bytes = await file.readAsBytes();
        final base64String = base64Encode(bytes);
        // Determine file extension to create correct mime type
        final ext = result.files.single.extension ?? 'png';
        return "data:image/$ext;base64,$base64String";
      }
    } catch (e) {
      print("Error picking mobile image attachment: $e");
    }
    return null;
  }
}
