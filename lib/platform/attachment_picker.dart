import 'attachment_picker_stub.dart'
    if (dart.library.html) 'attachment_picker_web.dart';

abstract class AttachmentPicker {
  Future<String?> pickImageAsDataUrl();

  static AttachmentPicker create() => getAttachmentPicker();
}
