import 'package:flutter/foundation.dart';

enum P2PCallState { idle, outgoing, incoming, connecting, active }

enum VideoStreamPreset {
  ultra4k60(
    id: '4k60',
    label: '4K Ultra HD • 60 FPS',
    shortLabel: '4K@60',
    badge: '4K UHD 60fps',
    width: 3840,
    height: 2160,
    frameRate: 60,
    bitrateKbps: 35000,
    minBitrateKbps: 8000,
    startBitrateKbps: 18000,
  ),
  ultra4k30(
    id: '4k30',
    label: '4K Ultra HD • 30 FPS',
    shortLabel: '4K@30',
    badge: '4K UHD 30fps',
    width: 3840,
    height: 2160,
    frameRate: 30,
    bitrateKbps: 22000,
    minBitrateKbps: 6000,
    startBitrateKbps: 14000,
  ),
  quad2k60(
    id: '2k60',
    label: '2K Quad HD • 60 FPS',
    shortLabel: '2K@60',
    badge: '2K QHD 60fps',
    width: 2560,
    height: 1440,
    frameRate: 60,
    bitrateKbps: 16000,
    minBitrateKbps: 4000,
    startBitrateKbps: 10000,
  ),
  fullHd60(
    id: '1080p60',
    label: 'Full HD • 60 FPS',
    shortLabel: '1080p@60',
    badge: '1080p 60fps',
    width: 1920,
    height: 1080,
    frameRate: 60,
    bitrateKbps: 9000,
    minBitrateKbps: 3000,
    startBitrateKbps: 6000,
  ),
  fullHd30(
    id: '1080p30',
    label: 'Full HD • 30 FPS',
    shortLabel: '1080p@30',
    badge: 'HD 1080p',
    width: 1920,
    height: 1080,
    frameRate: 30,
    bitrateKbps: 5000,
    minBitrateKbps: 2000,
    startBitrateKbps: 3500,
  ),
  hd30(
    id: '720p30',
    label: 'HD • 30 FPS',
    shortLabel: '720p@30',
    badge: 'HD 720p',
    width: 1280,
    height: 720,
    frameRate: 30,
    bitrateKbps: 2500,
    minBitrateKbps: 1000,
    startBitrateKbps: 1800,
  ),
  economy(
    id: '480p24',
    label: 'Econômico • 24 FPS',
    shortLabel: '480p@24',
    badge: 'SD 480p',
    width: 854,
    height: 480,
    frameRate: 24,
    bitrateKbps: 1000,
    minBitrateKbps: 400,
    startBitrateKbps: 800,
  );

  const VideoStreamPreset({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.badge,
    required this.width,
    required this.height,
    required this.frameRate,
    required this.bitrateKbps,
    required this.minBitrateKbps,
    required this.startBitrateKbps,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String badge;
  final int width;
  final int height;
  final int frameRate;
  final int bitrateKbps;
  final int minBitrateKbps;
  final int startBitrateKbps;

  static VideoStreamPreset fromId(String id) {
    for (final preset in values) {
      if (preset.id == id) return preset;
    }
    return VideoStreamPreset.ultra4k60;
  }
}

abstract final class P2PMediaSdp {
  static bool get isDesktopPlatform =>
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  static String optimize(String sdp, VideoStreamPreset preset) {
    final lines = sdp.split('\r\n');
    final result = <String>[];
    var inVideo = false;

    for (final line in lines) {
      if (line.startsWith('m=audio')) {
        inVideo = false;
        result
          ..add(line)
          ..add('b=AS:128')
          ..add('b=TIAS:128000');
        continue;
      }
      if (line.startsWith('m=video')) {
        inVideo = true;
        result
          ..add(line)
          ..add('b=AS:${preset.bitrateKbps}')
          ..add('b=TIAS:${preset.bitrateKbps * 1000}');
        continue;
      }
      if (inVideo && (line.startsWith('b=AS:') || line.startsWith('b=TIAS:'))) {
        continue;
      }
      if (inVideo && line.startsWith('a=fmtp:')) {
        final maxMbps =
            (preset.width * preset.height * preset.frameRate) ~/ 256;
        final maxFs = (preset.width * preset.height) ~/ 256;
        var modified = line;
        if (!modified.contains('x-google-min-bitrate')) {
          modified += ';x-google-min-bitrate=${preset.minBitrateKbps}';
        }
        if (!modified.contains('x-google-start-bitrate')) {
          modified += ';x-google-start-bitrate=${preset.startBitrateKbps}';
        }
        if (!modified.contains('x-google-max-bitrate')) {
          modified += ';x-google-max-bitrate=${preset.bitrateKbps}';
        }
        if (!modified.contains('max-fps')) {
          modified += ';max-fps=${preset.frameRate}';
        }
        if (!modified.contains('max-fs')) {
          modified += ';max-fs=$maxFs';
        }
        if (!modified.contains('max-mbps')) {
          modified += ';max-mbps=$maxMbps';
        }
        result.add(modified);
        continue;
      }
      result.add(line);
    }
    return result.join('\r\n');
  }
}
