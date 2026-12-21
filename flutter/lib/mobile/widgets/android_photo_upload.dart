import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('com.rusttable.remote/photo');
bool _photoInProgress = false;

String? androidPhotoTargetHost(String peerId) {
  final match =
      RegExp(r'^([a-zA-Z0-9.-]+)(?::[0-9]{1,5})?$').firstMatch(peerId.trim());
  final host = match?.group(1);
  if (host == null || host.length > 253) return null;
  final labels = host.split('.');
  if (labels.length == 4 &&
      labels.every((label) =>
          RegExp(r'^(0|[1-9][0-9]{0,2})$').hasMatch(label) &&
          int.parse(label) <= 255)) {
    return host;
  }
  final dnsLabel = RegExp(r'^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$');
  if (labels.length > 1 &&
      RegExp(r'[a-zA-Z]').hasMatch(labels.last) &&
      labels.every(dnsLabel.hasMatch)) {
    return host;
  }
  return null;
}

Future<void> takeAndSendAndroidPhoto(
    BuildContext context, String peerId) async {
  if (_photoInProgress) return;
  final chinese = Localizations.localeOf(context).languageCode == 'zh';
  void show(String zh, String en, {Duration? duration}) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(chinese ? zh : en),
        duration: duration ?? const Duration(seconds: 4),
      ));
  }

  final host = androidPhotoTargetHost(peerId);
  if (host == null) {
    show('请通过局域网或 Tailscale IP 连接电脑。',
        'Connect to the PC using its LAN or Tailscale IP.');
    return;
  }

  _photoInProgress = true;
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'uploadStarted') {
      show('正在上传…', 'Uploading photo…', duration: const Duration(seconds: 30));
    }
  });
  try {
    final result = await _channel.invokeMapMethod<String, Object?>(
        'takeAndUpload', {'targetHost': host});
    if (result?['ok'] == true) {
      if (result?['clipboard'] == true) {
        show('已发送到电脑并复制，直接 Ctrl+V 粘贴。',
            'Sent and copied to the PC clipboard. Press Ctrl+V to paste.');
      } else {
        show('已发送到电脑，未复制到剪贴板。', 'Sent to the PC. Clipboard copy failed.');
      }
      return;
    }
    switch (result?['error']) {
      case 'cancelled':
        return;
      case 'camera_unavailable':
        show('无法打开相机。', 'Could not open the camera.');
        break;
      case 'invalid_photo':
        show('无法读取拍摄的照片。', 'Could not read the captured photo.');
        break;
      case 'receiver_rejected':
        show('电脑接收器拒绝了上传。', 'The PC photo receiver rejected the upload.');
        break;
      default:
        show('上传失败，请确认电脑上的照片接收器已启动。',
            'Upload failed. Check that the photo receiver is running on the PC.');
    }
  } on PlatformException {
    show('无法拍照并发送。', 'Could not capture and send the photo.');
  } on MissingPluginException {
    show('此设备无法拍照并发送。', 'Photo upload is unavailable on this device.');
  } finally {
    _channel.setMethodCallHandler(null);
    _photoInProgress = false;
  }
}
