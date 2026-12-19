import 'dart:typed_data';

/// A top-level ISO Base Media File Format (ISOBMFF) box.
class IsoBmffBox {
  const IsoBmffBox({
    required this.type,
    required this.offset,
    required this.size,
    required this.headerSize,
  });

  final String type;
  final int offset;
  final int size;
  final int headerSize;

  int get payloadOffset => offset + headerSize;
  int get endOffset => offset + size;
}

/// Result of validating a complete sequence of top-level MP4 boxes.
class IsoBmffInspection {
  const IsoBmffInspection({
    required this.boxes,
    required this.isValid,
    required this.hasInitializationSegment,
    required this.hasMediaFragment,
    this.error,
  });

  final List<IsoBmffBox> boxes;
  final bool isValid;
  final bool hasInitializationSegment;
  final bool hasMediaFragment;
  final String? error;

  bool get isFragmentedMp4 =>
      isValid && hasInitializationSegment && hasMediaFragment;
}

/// Defensive top-level ISO BMFF parser. It validates box boundaries only;
/// it does not claim that codecs, tracks, timestamps, or samples are playable.
class IsoBmffInspector {
  static const _minimumHeaderSize = 8;
  static const _extendedHeaderSize = 16;

  static IsoBmffInspection inspect(Uint8List bytes) {
    final boxes = <IsoBmffBox>[];
    var offset = 0;

    while (offset < bytes.length) {
      final remaining = bytes.length - offset;
      if (remaining < _minimumHeaderSize) {
        return _invalid(boxes, 'Cabeçalho de caixa incompleto no offset $offset.');
      }

      final data = ByteData.sublistView(bytes);
      final size32 = data.getUint32(offset, Endian.big);
      final typeBytes = bytes.sublist(offset + 4, offset + 8);
      final type = String.fromCharCodes(typeBytes);
      if (!_isValidType(typeBytes)) {
        return _invalid(boxes, 'Tipo de caixa inválido no offset $offset.');
      }

      var headerSize = _minimumHeaderSize;
      late final int boxSize;
      if (size32 == 1) {
        if (remaining < _extendedHeaderSize) {
          return _invalid(boxes, 'Tamanho estendido incompleto no offset $offset.');
        }
        final extended = data.getUint64(offset + 8, Endian.big);
        if (extended > 0x7fffffffffffffff) {
          return _invalid(boxes, 'Tamanho estendido excede o limite suportado.');
        }
        boxSize = extended;
        headerSize = _extendedHeaderSize;
      } else if (size32 == 0) {
        boxSize = remaining;
      } else {
        boxSize = size32;
      }

      if (boxSize < headerSize) {
        return _invalid(boxes, 'Caixa $type menor que seu cabeçalho.');
      }
      if (boxSize > remaining) {
        return _invalid(boxes, 'Caixa $type truncada: declara $boxSize bytes, restam $remaining.');
      }

      boxes.add(IsoBmffBox(
        type: type,
        offset: offset,
        size: boxSize,
        headerSize: headerSize,
      ));
      offset += boxSize;
    }

    final types = boxes.map((box) => box.type).toSet();
    return IsoBmffInspection(
      boxes: List.unmodifiable(boxes),
      isValid: true,
      hasInitializationSegment: types.contains('ftyp') && types.contains('moov'),
      hasMediaFragment: types.contains('moof') && types.contains('mdat'),
    );
  }

  static bool _isValidType(List<int> bytes) =>
      bytes.length == 4 && bytes.every((byte) =>
          (byte >= 0x20 && byte <= 0x7e) || byte >= 0x80);

  static IsoBmffInspection _invalid(List<IsoBmffBox> boxes, String error) =>
      IsoBmffInspection(
        boxes: List.unmodifiable(boxes),
        isValid: false,
        hasInitializationSegment: false,
        hasMediaFragment: false,
        error: error,
      );
}
