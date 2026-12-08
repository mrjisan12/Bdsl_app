import 'package:bdsl/core/services/camera_frame_encoder.dart';
import 'package:camera/camera.dart';
// ignore: depend_on_referenced_packages
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;

CameraImage _fakeYuvImage({int width = 640, int height = 480}) {
  final yBytes = Uint8List(width * height)..fillRange(0, width * height, 128);
  final uvRowStride = width;
  final uvSize = uvRowStride * (height ~/ 2);
  final uBytes = Uint8List(uvSize)..fillRange(0, uvSize, 128);
  final vBytes = Uint8List(uvSize)..fillRange(0, uvSize, 128);

  return CameraImage.fromPlatformInterface(
    CameraImageData(
      format: const CameraImageFormat(ImageFormatGroup.yuv420, raw: 35),
      width: width,
      height: height,
      planes: [
        CameraImagePlane(bytes: yBytes, bytesPerRow: width, bytesPerPixel: 1),
        CameraImagePlane(bytes: uBytes, bytesPerRow: uvRowStride, bytesPerPixel: 2),
        CameraImagePlane(bytes: vBytes, bytesPerRow: uvRowStride, bytesPerPixel: 2),
      ],
    ),
  );
}

void main() {
  test('computeRotationDegrees returns upright angles for front & back', () {
    const front = CameraDescription(
      name: '1',
      lensDirection: CameraLensDirection.front,
      sensorOrientation: 270,
    );
    const back = CameraDescription(
      name: '0',
      lensDirection: CameraLensDirection.back,
      sensorOrientation: 90,
    );

    expect(
      CameraFrameEncoder.computeRotationDegrees(
        camera: front,
        deviceOrientation: DeviceOrientation.portraitUp,
      ),
      270,
    );
    expect(
      CameraFrameEncoder.computeRotationDegrees(
        camera: back,
        deviceOrientation: DeviceOrientation.portraitUp,
      ),
      90,
    );
  });

  test('toJpegAsync encodes and rotates YUV420 in isolate', () async {
    final cameraImage = _fakeYuvImage();
    const encoder = CameraFrameEncoder();
    final jpg = await encoder.toJpegAsync(
      cameraImage,
      rotationDegrees: 270,
      targetShortSide: 224,
      quality: 68,
    );

    final decoded = image.decodeJpg(jpg);
    expect(decoded, isNotNull);
    expect(decoded!.width, 224);
    expect(decoded.height, 299);
  });

  test('PersistentFrameEncoder encodes single and batch jobs', () async {
    final cameraImage = _fakeYuvImage();
    final encoder = PersistentFrameEncoder();
    try {
      final single = await encoder.toJpegAsync(
        cameraImage,
        rotationDegrees: 90,
        targetShortSide: 224,
      );
      final jobs = List.generate(
        4,
        (_) => encoder.snapshot(cameraImage, rotationDegrees: 270),
      );
      final batch = await encoder.encodeBatch(jobs);
      expect(image.decodeJpg(single)?.width, 224);
      expect(batch, hasLength(4));
      expect(image.decodeJpg(batch.first)?.width, 224);
    } finally {
      encoder.dispose();
    }
  });
}
