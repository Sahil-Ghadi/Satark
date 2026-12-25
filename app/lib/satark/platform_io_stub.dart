import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';

Future<String> extractScreenshotText(String path) async {
  throw const FormatException('web_ocr_note');
}

Future<MultipartFile> audioMultipartFromFile(
  PlatformFile file,
  String mime,
) async {
  final len = await file.length();
  if (len == null || len <= 0 || len > 15 * 1024 * 1024) {
    throw const FormatException('upload_audio');
  }
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty || bytes.length > 15 * 1024 * 1024) {
    throw const FormatException('upload_audio');
  }
  return MultipartFile.fromBytes(
    bytes,
    filename: file.name,
    contentType: DioMediaType('audio', mime),
  );
}

