import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexora/src/models/message.dart';
import 'package:nexora/src/models/scheduled_message.dart';
import 'package:nexora/src/models/seting.dart';
import 'package:nexora/src/services/scheduled_message_service.dart';
import 'package:nexora/src/views/widgets/app_theme.dart';
import 'package:nexora/src/views/widgets/sketch_canvas_widget.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  group('Novas Features e Design System do Nexora', () {
    test('Serialização e desserialização de Checklist, Rascunho e Mídia em Message', () {
      final now = DateTime.utc(2026, 12, 10, 15, 0);
      final sketch = SketchDocument(
        showGrid: true,
        strokes: const [
          VectorStroke(
            colorHex: 0xFF00DC82,
            width: 4.0,
            points: [Offset(0.1, 0.2), Offset(0.5, 0.75)],
          ),
        ],
      );

      final msg = Message(
        messageId: 42,
        sentAt: now,
        textMsg: '☑️ Checklist: Deploy P2P',
        senderId: 'alice_key',
        sessionId: 'conv_1',
        mediaType: 'checklist',
        checklistId: 'cid-123',
        checklistTitle: 'Deploy P2P',
        checklistItems: const ['Validar chaves Ed25519', 'Testar canal WebRTC'],
        checklistDone: const {
          '0': ['alice_key'],
        },
        sketchData: sketch.encode(),
        mediaFilePath: '/tmp/foto_teste.jpg',
        mediaFileName: 'foto_teste.jpg',
        mediaFileSize: 184320,
        mediaPreviewBase64: 'YWJjZA==',
      );

      final restored = Message.fromJson(msg.toJson());
      expect(restored.mediaType, 'checklist');
      expect(restored.checklistId, 'cid-123');
      expect(restored.checklistTitle, 'Deploy P2P');
      expect(restored.checklistItems, hasLength(2));
      expect(restored.checklistDone['0'], contains('alice_key'));
      expect(restored.mediaFileName, 'foto_teste.jpg');
      expect(restored.mediaFileSize, 184320);
      expect(restored.mediaPreviewBase64, 'YWJjZA==');

      final decodedSketch = SketchDocument.tryDecode(restored.sketchData);
      expect(decodedSketch, isNotNull);
      expect(decodedSketch!.strokes, hasLength(1));
      expect(decodedSketch.strokes.first.points, hasLength(2));
      expect(decodedSketch.strokes.first.colorHex, 0xFF00DC82);
    });

    test('Novos temas, cores de destaque e wallpapers em Setting e AppTheme', () {
      const setting = Setting(
        accentColor: 'cyan',
        chatWallpaper: 'aurora',
        autoLockOnBackground: true,
      );
      final restored = Setting.fromJson(setting.toJson());
      expect(restored.accentColor, 'cyan');
      expect(restored.chatWallpaper, 'aurora');
      expect(restored.autoLockOnBackground, isTrue);

      expect(AppTheme.resolveAccentColor('cyan'), const Color(0xFF06B6D4));
      expect(AppTheme.resolveAccentColor('emerald'), const Color(0xFF10B981));
    });

    test('Agendamento Multimídia (Texto, Imagem, Vídeo e Áudio) e Staging Local', () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final tempDir = await Directory.systemTemp.createTemp('nexora_sched_test_');
      final service = ScheduledMessageService(
        stagingDirectoryProvider: () async => tempDir,
      );

      try {
        final stagedVideo = await service.stageMediaStream(
          scheduleId: 'sched_vid_1',
          originalName: 'demo clip.mp4',
          byteStream: Stream.fromIterable([
            [1, 2, 3, 4],
            [5, 6, 7, 8, 9, 10],
          ]),
          kind: ScheduledMediaKind.video,
        );
        expect(stagedVideo.size, 10);
        expect(File(stagedVideo.stagedPath).existsSync(), isTrue);

        final futureTime = DateTime.now().add(const Duration(minutes: 30));

        // 1. Texto
        final textMsg = ScheduledMessage(
          id: 's_txt',
          conversationId: 'conv_a',
          content: 'Olá no futuro!',
          scheduledFor: futureTime,
          createdAt: DateTime.now(),
          mediaKind: ScheduledMediaKind.text,
        );

        // 2. Imagem
        final imgMsg = ScheduledMessage(
          id: 's_img',
          conversationId: 'conv_a',
          content: 'Foto da arquitetura',
          scheduledFor: futureTime.add(const Duration(minutes: 5)),
          createdAt: DateTime.now(),
          mediaKind: ScheduledMediaKind.image,
          mediaFilePath: '/tmp/arch.png',
          mediaFileName: 'arch.png',
          mediaFileSize: 51200,
          inlinePreviewBase64: 'dGh1bWI=',
        );

        // 3. Vídeo (usando arquivo em staging)
        final vidMsg = ScheduledMessage(
          id: 's_vid',
          conversationId: 'conv_a',
          content: 'Demonstração 4K',
          scheduledFor: futureTime.add(const Duration(minutes: 10)),
          createdAt: DateTime.now(),
          mediaKind: ScheduledMediaKind.video,
          mediaFilePath: stagedVideo.stagedPath,
          mediaFileName: 'demo_clip.mp4',
          mediaFileSize: stagedVideo.size,
        );

        // 4. Áudio (Nota de Voz)
        final audioMsg = ScheduledMessage(
          id: 's_aud',
          conversationId: 'conv_a',
          content: 'Lembrete por voz',
          scheduledFor: futureTime.add(const Duration(minutes: 15)),
          createdAt: DateTime.now(),
          mediaKind: ScheduledMediaKind.audio,
          isVoiceNote: true,
          audioDurationSeconds: 18,
          audioWaveform: const [0.3, 0.8, 0.6, 1.0],
        );

        await service.scheduleMessage(textMsg);
        await service.scheduleMessage(imgMsg);
        await service.scheduleMessage(vidMsg);
        await service.scheduleMessage(audioMsg);

        final loaded = service.getMessagesForConversation('conv_a');
        expect(loaded, hasLength(4));
        expect(loaded[0].mediaKind, ScheduledMediaKind.text);
        expect(loaded[1].mediaKind, ScheduledMediaKind.image);
        expect(loaded[1].inlinePreviewBase64, 'dGh1bWI=');
        expect(loaded[2].mediaKind, ScheduledMediaKind.video);
        expect(loaded[2].mediaFileSize, 10);
        expect(loaded[3].mediaKind, ScheduledMediaKind.audio);
        expect(loaded[3].isVoiceNote, isTrue);
        expect(loaded[3].audioDurationSeconds, 18);

        // Marca aguardando conexão P2P e depois reagenda
        await service.markWaitingForPeer('s_vid');
        expect(
          service
              .getMessagesForConversation('conv_a')
              .firstWhere((m) => m.id == 's_vid')
              .waitingForPeer,
          isTrue,
        );

        await service.rescheduleMessage(
          's_vid',
          futureTime.add(const Duration(hours: 2)),
        );
        expect(
          service
              .getMessagesForConversation('conv_a')
              .firstWhere((m) => m.id == 's_vid')
              .waitingForPeer,
          isFalse,
        );

        // Cancelamento limpa arquivo em staging
        await service.cancelMessage('s_vid');
        expect(File(stagedVideo.stagedPath).existsSync(), isFalse);
      } finally {
        service.dispose();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}
