import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

Future<String> extractScreenshotText(String path) async {
  final latin = TextRecognizer(script: TextRecognitionScript.latin);
  final devanagari = TextRecognizer(script: TextRecognitionScript.devanagiri);
  try {
    if (await File(path).length() > 15 * 1024 * 1024) {
      throw const FormatException('ocr_empty');
    }
    final image = InputImage.fromFilePath(path);
    final english = (await latin.processImage(image)).text;
    final native = defaultTargetPlatform == TargetPlatform.android
        ? (await devanagari.processImage(image)).text
        : '';
    final primary = RegExp(r'[\u0900-\u097F]').hasMatch(native)
        ? native
        : english;
    final lines = primary.split('\n');
    if (primary == native) {
      for (final line in english.split('\n')) {
        if (line.trim().isNotEmpty &&
            !primary.toLowerCase().contains(line.trim().toLowerCase())) {
          lines.add(line);
        }
      }
    }
    return lines.join('\n').trim();
  } finally {
    await latin.close();
    await devanagari.close();
  }
}

Future<MultipartFile> audioMultipartFromFile(
  PlatformFile file,
  String mime,
) async {
  if (file.path == null || await File(file.path!).length() > 15 * 1024 * 1024) {
    throw const FormatException('upload_audio');
  }
  return MultipartFile.fromFile(
    file.path!,
    filename: file.name,
    contentType: DioMediaType('audio', mime),
  );
}

