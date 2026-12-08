import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as image;

class _PlaneData {
  const _PlaneData({
    required this.bytes,
    required this.bytesPerRow,
    required this.bytesPerPixel,
  });

  final Uint8List bytes;
  final int bytesPerRow;
  final int bytesPerPixel;
}

class FrameEncodeJob {
  const FrameEncodeJob._({
    required this.width,
    required this.height,
    required this.formatGroup,
    required List<_PlaneData> planes,
    required this.rotationDegrees,
    required this.mirrorHorizontal,
    required this.targetShortSide,
    required this.quality,
  }) : _planes = planes;

  final int width;
  final int height;
  final ImageFormatGroup formatGroup;
  final List<_PlaneData> _planes;
  final int rotationDegrees;
  final bool mirrorHorizontal;
  final int targetShortSide;
  final int quality;
}

class CameraFrameEncoder {
  const CameraFrameEncoder();

  static int computeRotationDegrees({
    required CameraDescription camera,
    required DeviceOrientation deviceOrientation,
  }) {
    final deviceDegrees = switch (deviceOrientation) {
      DeviceOrientation.portraitUp => 0,
      DeviceOrientation.landscapeLeft => 90,
      DeviceOrientation.portraitDown => 180,
      DeviceOrientation.landscapeRight => 270,
    };

    if (camera.lensDirection == CameraLensDirection.front) {
      return (camera.sensorOrientation + deviceDegrees) % 360;
    }
    return (camera.sensorOrientation - deviceDegrees + 360) % 360;
  }

  FrameEncodeJob snapshot(
    CameraImage cameraImage, {
    int rotationDegrees = 0,
    bool mirrorHorizontal = false,
    int targetShortSide = 224,
    int quality = 68,
  }) {
    return FrameEncodeJob._(
      width: cameraImage.width,
      height: cameraImage.height,
      formatGroup: cameraImage.format.group,
      planes: cameraImage.planes
          .map(
            (plane) => _PlaneData(
              bytes: Uint8List.fromList(plane.bytes),
              bytesPerRow: plane.bytesPerRow,
              bytesPerPixel: math.max(1, plane.bytesPerPixel ?? 1),
            ),
          )
          .toList(growable: false),
      rotationDegrees: rotationDegrees,
      mirrorHorizontal: mirrorHorizontal,
      targetShortSide: targetShortSide,
      quality: quality,
    );
  }

  Future<Uint8List> toJpegAsync(
    CameraImage cameraImage, {
    int rotationDegrees = 0,
    bool mirrorHorizontal = false,
    int targetShortSide = 224,
    int quality = 68,
  }) {
    final job = snapshot(
      cameraImage,
      rotationDegrees: rotationDegrees,
      mirrorHorizontal: mirrorHorizontal,
      targetShortSide: targetShortSide,
      quality: quality,
    );
    return Isolate.run(() => _encodeInIsolate(job));
  }

  Uint8List toJpeg(
    CameraImage cameraImage, {
    int rotationDegrees = 0,
    bool mirrorHorizontal = false,
    int targetShortSide = 224,
    int quality = 68,
  }) {
    final job = FrameEncodeJob._(
      width: cameraImage.width,
      height: cameraImage.height,
      formatGroup: cameraImage.format.group,
      planes: cameraImage.planes
          .map(
            (plane) => _PlaneData(
              bytes: plane.bytes,
              bytesPerRow: plane.bytesPerRow,
              bytesPerPixel: math.max(1, plane.bytesPerPixel ?? 1),
            ),
          )
          .toList(growable: false),
      rotationDegrees: rotationDegrees,
      mirrorHorizontal: mirrorHorizontal,
      targetShortSide: targetShortSide,
      quality: quality,
    );
    return _encodeInIsolate(job);
  }
}

/// Reuses a single background Isolate across frames to avoid per-frame spawn overhead.
class PersistentFrameEncoder {
  PersistentFrameEncoder();

  final _encoder = const CameraFrameEncoder();
  Isolate? _isolate;
  SendPort? _workerPort;
  ReceivePort? _receivePort;
  Future<SendPort>? _starting;
  int _nextId = 0;
  final Map<int, Completer<Object?>> _pending = {};
  bool _disposed = false;

  FrameEncodeJob snapshot(
    CameraImage cameraImage, {
    int rotationDegrees = 0,
    bool mirrorHorizontal = false,
    int targetShortSide = 224,
    int quality = 68,
  }) {
    return _encoder.snapshot(
      cameraImage,
      rotationDegrees: rotationDegrees,
      mirrorHorizontal: mirrorHorizontal,
      targetShortSide: targetShortSide,
      quality: quality,
    );
  }

  Future<Uint8List> encodeJob(FrameEncodeJob job) async {
    final result = await _sendRequest(job);
    return result as Uint8List;
  }

  Future<List<Uint8List>> encodeBatch(List<FrameEncodeJob> jobs) async {
    final result = await _sendRequest(jobs);
    return (result as List<dynamic>).cast<Uint8List>();
  }

  Future<Uint8List> toJpegAsync(
    CameraImage cameraImage, {
    int rotationDegrees = 0,
    bool mirrorHorizontal = false,
    int targetShortSide = 224,
    int quality = 68,
  }) {
    final job = snapshot(
      cameraImage,
      rotationDegrees: rotationDegrees,
      mirrorHorizontal: mirrorHorizontal,
      targetShortSide: targetShortSide,
      quality: quality,
    );
    return encodeJob(job);
  }

  Future<Object?> _sendRequest(Object payload) async {
    if (_disposed) {
      throw StateError('PersistentFrameEncoder is disposed');
    }
    final port = await _ensureWorker();
    final id = ++_nextId;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    port.send((id, payload));
    return completer.future;
  }

  Future<SendPort> _ensureWorker() {
    if (_workerPort != null) return Future.value(_workerPort!);
    if (_starting != null) return _starting!;

    final starter = Completer<SendPort>();
    final receive = ReceivePort();
    _receivePort = receive;

    receive.listen((message) {
      if (message is SendPort) {
        _workerPort = message;
        if (!starter.isCompleted) starter.complete(message);
        return;
      }
      if (message is (int, Object?, Object?)) {
        final (id, result, error) = message;
        final completer = _pending.remove(id);
        if (completer == null) return;
        if (error != null) {
          completer.completeError(StateError('$error'));
        } else {
          completer.complete(result);
        }
      }
    });

    _starting = Isolate.spawn(_workerMain, receive.sendPort).then((iso) {
      _isolate = iso;
      return starter.future;
    });
    return _starting!;
  }

  void dispose() {
    _disposed = true;
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('PersistentFrameEncoder disposed'));
      }
    }
    _pending.clear();
    _receivePort?.close();
    _isolate?.kill(priority: Isolate.immediate);
    _receivePort = null;
    _isolate = null;
    _workerPort = null;
    _starting = null;
  }
}

void _workerMain(SendPort replyPort) {
  final inbox = ReceivePort();
  replyPort.send(inbox.sendPort);
  inbox.listen((message) {
    if (message is (int, Object)) {
      final (id, payload) = message;
      try {
        if (payload is FrameEncodeJob) {
          replyPort.send((id, _encodeInIsolate(payload), null));
        } else if (payload is List<FrameEncodeJob>) {
          final out = payload.map(_encodeInIsolate).toList(growable: false);
          replyPort.send((id, out, null));
        }
      } catch (error) {
        replyPort.send((id, null, '$error'));
      }
    }
  });
}

Uint8List _encodeInIsolate(FrameEncodeJob job) {
  final rgb = switch (job.formatGroup) {
    ImageFormatGroup.bgra8888 => _fromBgra8888(job),
    ImageFormatGroup.yuv420 => _fromYuv420(job),
    ImageFormatGroup.nv21 => _fromNv21(job),
    _ => throw UnsupportedError(
        'Unsupported camera format: ${job.formatGroup}',
      ),
  };
  return Uint8List.fromList(image.encodeJpg(rgb, quality: job.quality));
}

(int dstW, int dstH) _computeOutputDimensions(FrameEncodeJob job) {
  final srcShort = math.min(job.width, job.height);
  final scale = srcShort > job.targetShortSide && job.targetShortSide > 0
      ? job.targetShortSide / srcShort
      : 1.0;
  final scaledW = math.max(1, (job.width * scale).round());
  final scaledH = math.max(1, (job.height * scale).round());
  final quarterTurns = ((job.rotationDegrees % 360) + 360) % 360;
  if (quarterTurns == 90 || quarterTurns == 270) {
    return (scaledH, scaledW);
  }
  return (scaledW, scaledH);
}

(int, int, int, int, int, bool)? _cachedLutKey;
List<int>? _cachedLut;

List<int> _precomputeCoordLut(
  int dstW,
  int dstH,
  int srcW,
  int srcH,
  int rotationDegrees,
  bool mirrorHorizontal,
) {
  final rot = ((rotationDegrees % 360) + 360) % 360;
  final key = (dstW, dstH, srcW, srcH, rot, mirrorHorizontal);
  if (_cachedLutKey == key && _cachedLut != null) {
    return _cachedLut!;
  }
  // Interleaved [srcX0, srcY0, srcX1, srcY1, ...] for each destination pixel.
  final lut = List<int>.filled(dstW * dstH * 2, 0);
  var idx = 0;
  for (var dy = 0; dy < dstH; dy++) {
    for (var dx = 0; dx < dstW; dx++) {
      final effX = mirrorHorizontal ? (dstW - 1 - dx) : dx;
      switch (rot) {
        case 90:
          lut[idx++] = (dy * srcW) ~/ dstH;
          lut[idx++] = ((dstW - 1 - effX) * srcH) ~/ dstW;
        case 180:
          lut[idx++] = ((dstW - 1 - effX) * srcW) ~/ dstW;
          lut[idx++] = ((dstH - 1 - dy) * srcH) ~/ dstH;
        case 270:
          lut[idx++] = ((dstH - 1 - dy) * srcW) ~/ dstH;
          lut[idx++] = (effX * srcH) ~/ dstW;
        default:
          lut[idx++] = (effX * srcW) ~/ dstW;
          lut[idx++] = (dy * srcH) ~/ dstH;
      }
    }
  }
  _cachedLutKey = key;
  _cachedLut = lut;
  return lut;
}

image.Image _fromBgra8888(FrameEncodeJob job) {
  final plane = job._planes.first;
  final bytes = plane.bytes;
  final rowStride = plane.bytesPerRow;
  final pxStride = plane.bytesPerPixel;
  final (dstW, dstH) = _computeOutputDimensions(job);
  final lut = _precomputeCoordLut(
    dstW,
    dstH,
    job.width,
    job.height,
    job.rotationDegrees,
    job.mirrorHorizontal,
  );
  final out = Uint8List(dstW * dstH * 3);
  var outIdx = 0;
  var lutIdx = 0;
  final total = dstW * dstH;
  for (var i = 0; i < total; i++) {
    final srcX = lut[lutIdx++];
    final srcY = lut[lutIdx++];
    final offset = srcY * rowStride + srcX * pxStride;
    out[outIdx++] = bytes[offset + 2];
    out[outIdx++] = bytes[offset + 1];
    out[outIdx++] = bytes[offset];
  }
  return image.Image.fromBytes(
    width: dstW,
    height: dstH,
    bytes: out.buffer,
    numChannels: 3,
    order: image.ChannelOrder.rgb,
  );
}

image.Image _fromYuv420(FrameEncodeJob job) {
  final yPlane = job._planes[0];
  final uPlane = job._planes[1];
  final vPlane = job._planes[2];
  final yBytes = yPlane.bytes;
  final uBytes = uPlane.bytes;
  final vBytes = vPlane.bytes;
  final yRow = yPlane.bytesPerRow;
  final yPx = yPlane.bytesPerPixel;
  final uRow = uPlane.bytesPerRow;
  final uPx = uPlane.bytesPerPixel;
  final vRow = vPlane.bytesPerRow;
  final vPx = vPlane.bytesPerPixel;

  final (dstW, dstH) = _computeOutputDimensions(job);
  final lut = _precomputeCoordLut(
    dstW,
    dstH,
    job.width,
    job.height,
    job.rotationDegrees,
    job.mirrorHorizontal,
  );
  final out = Uint8List(dstW * dstH * 3);
  var outIdx = 0;
  var lutIdx = 0;
  final total = dstW * dstH;
  for (var i = 0; i < total; i++) {
    final srcX = lut[lutIdx++];
    final srcY = lut[lutIdx++];
    final uvRow = srcY >> 1;
    final uvCol = srcX >> 1;
    final yValue = yBytes[srcY * yRow + srcX * yPx];
    final uValue = uBytes[uvRow * uRow + uvCol * uPx];
    final vValue = vBytes[uvRow * vRow + uvCol * vPx];

    final uf = uValue - 128;
    final vf = vValue - 128;
    out[outIdx++] = (yValue + ((1436 * vf) >> 10)).clamp(0, 255);
    out[outIdx++] = (yValue - ((352 * uf + 731 * vf) >> 10)).clamp(0, 255);
    out[outIdx++] = (yValue + ((1814 * uf) >> 10)).clamp(0, 255);
  }
  return image.Image.fromBytes(
    width: dstW,
    height: dstH,
    bytes: out.buffer,
    numChannels: 3,
    order: image.ChannelOrder.rgb,
  );
}

image.Image _fromNv21(FrameEncodeJob job) {
  final srcW = job.width;
  final srcH = job.height;
  final bytes = job._planes.first.bytes;
  final ySize = srcW * srcH;
  final (dstW, dstH) = _computeOutputDimensions(job);
  final lut = _precomputeCoordLut(
    dstW,
    dstH,
    srcW,
    srcH,
    job.rotationDegrees,
    job.mirrorHorizontal,
  );
  final out = Uint8List(dstW * dstH * 3);
  var outIdx = 0;
  var lutIdx = 0;
  final total = dstW * dstH;
  for (var i = 0; i < total; i++) {
    final srcX = lut[lutIdx++];
    final srcY = lut[lutIdx++];
    final yValue = bytes[srcY * srcW + srcX];
    final vuIndex = ySize + (srcY >> 1) * srcW + (srcX & ~1);
    final vValue = bytes[vuIndex];
    final uValue = bytes[vuIndex + 1];

    final uf = uValue - 128;
    final vf = vValue - 128;
    out[outIdx++] = (yValue + ((1436 * vf) >> 10)).clamp(0, 255);
    out[outIdx++] = (yValue - ((352 * uf + 731 * vf) >> 10)).clamp(0, 255);
    out[outIdx++] = (yValue + ((1814 * uf) >> 10)).clamp(0, 255);
  }
  return image.Image.fromBytes(
    width: dstW,
    height: dstH,
    bytes: out.buffer,
    numChannels: 3,
    order: image.ChannelOrder.rgb,
  );
}
