import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/iso_bmff_inspector.dart';

Uint8List _box(String type, List<int> payload, {bool extended = false}) {
  final headerSize = extended ? 16 : 8;
  final bytes = ByteData(headerSize + payload.length);
  if (extended) {
    bytes.setUint32(0, 1, Endian.big);
    bytes.setUint64(8, headerSize + payload.length, Endian.big);
  } else {
    bytes.setUint32(0, headerSize + payload.length, Endian.big);
  }
  for (var i = 0; i < 4; i++) {
    bytes.setUint8(4 + i, type.codeUnitAt(i));
  }
  for (var i = 0; i < payload.length; i++) {
    bytes.setUint8(headerSize + i, payload[i]);
  }
  return bytes.buffer.asUint8List();
}

Uint8List _join(List<Uint8List> parts) {
  final length = parts.fold<int>(0, (sum, part) => sum + part.length);
  final result = Uint8List(length);
  var offset = 0;
  for (final part in parts) {
    result.setRange(offset, offset + part.length, part);
    offset += part.length;
  }
  return result;
}

void main() {
  group('IsoBmffInspector', () {
    test('recognizes initialization and media fragment boxes', () {
      final bytes = _join([
        _box('ftyp', [0, 0, 0, 0]),
        _box('moov', [1]),
        _box('moof', [2]),
        _box('mdat', [3, 4, 5]),
      ]);

      final result = IsoBmffInspector.inspect(bytes);

      expect(result.isValid, isTrue);
      expect(result.isFragmentedMp4, isTrue);
      expect(result.boxes.map((box) => box.type),
          ['ftyp', 'moov', 'moof', 'mdat']);
    });

    test('supports extended-size boxes', () {
      final result = IsoBmffInspector.inspect(_box('mdat', [1, 2], extended: true));

      expect(result.isValid, isTrue);
      expect(result.boxes.single.headerSize, 16);
      expect(result.boxes.single.size, 18);
    });

    test('rejects truncated and undersized boxes', () {
      expect(IsoBmffInspector.inspect(Uint8List.fromList([0, 0, 0])).isValid,
          isFalse);
      expect(IsoBmffInspector.inspect(_box('mdat', [1]).sublist(0, 8)).isValid,
          isFalse);
      expect(
        IsoBmffInspector.inspect(Uint8List.fromList([
          0, 0, 0, 4, 109, 100, 97, 116,
        ])).isValid,
        isFalse,
      );
    });

    test('does not call an arbitrary valid box sequence fragmented MP4', () {
      final result = IsoBmffInspector.inspect(_box('free', [1, 2, 3]));

      expect(result.isValid, isTrue);
      expect(result.isFragmentedMp4, isFalse);
    });
  });
}
