import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_dua/services/chat_media.dart';

void main() {
  group('ChatMediaCodec', () {
    test('mengencode dan mendecode payload media', () {
      final info = ChatMediaInfo(
        kind: 'photo',
        path: 'chat/room/user/123_photo.jpg',
        name: 'IMG.PNG',
      );

      final encoded = ChatMediaCodec.encode(info);
      final decoded = ChatMediaCodec.decode(encoded);

      expect(decoded, isNotNull);
      expect(decoded!.kind, info.kind);
      expect(decoded.path, info.path);
      expect(decoded.name, info.name);
    });

    test('menolak pesan teks biasa dan kind tidak dikenal', () {
      expect(ChatMediaCodec.decode('halo'), isNull);
      final invalid = ChatMediaCodec.encode(
        const ChatMediaInfo(kind: 'text', path: 'chat/room/user/x'),
      );
      expect(ChatMediaCodec.decode(invalid), isNull);
    });
  });

  group('ChatMediaStorage', () {
    test('menghasilkan ekstensi dan MIME sesuai media', () {
      expect(ChatMediaStorage.extensionFor('voice', null), 'm4a');
      expect(ChatMediaStorage.mimeFor('voice', null), 'audio/mp4');
      expect(ChatMediaStorage.extensionFor('photo', 'IMG.PNG'), 'png');
      expect(ChatMediaStorage.mimeFor('photo', 'IMG.PNG'), 'image/png');
      expect(ChatMediaStorage.extensionFor('video', 'clip.mov'), 'mov');
      expect(ChatMediaStorage.mimeFor('video', 'clip.mov'), 'video/quicktime');
    });
  });
}
