import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:royal_pro_flutter/services/admin_content_service.dart';

void main() {
  test('compresses selected images into a Firestore-safe JPEG', () async {
    final source = image.Image(width: 2200, height: 1600);
    image.fill(source, color: image.ColorRgb8(20, 80, 140));
    final bytes = Uint8List.fromList(image.encodePng(source));
    final compressed = await AdminContentService.prepareImageBytes(bytes);
    expect(
      compressed.length,
      lessThanOrEqualTo(AdminContentService.maxFirestoreImageBytes),
    );
    expect(
      compressed.length,
      lessThanOrEqualTo(AdminContentService.recommendedImageBytes),
    );
    expect(compressed.length, greaterThan(3));
    expect(compressed[0], 0xff);
    expect(compressed[1], 0xd8);
    expect(compressed[2], 0xff);
    final decoded = image.decodeImage(compressed);
    expect(decoded, isNotNull);
    expect(
      decoded!.width,
      lessThanOrEqualTo(AdminContentService.maxCoverImageDimension),
    );
    expect(
      decoded.height,
      lessThanOrEqualTo(AdminContentService.maxCoverImageDimension),
    );
  });

  test('rejects invalid image input before it reaches Firestore', () async {
    await expectLater(
      AdminContentService.prepareImageBytes(Uint8List.fromList([1, 2, 3, 4])),
      throwsFormatException,
    );
  });
}
