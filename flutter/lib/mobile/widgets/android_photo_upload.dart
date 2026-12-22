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

enum _PhotoSource { camera, gallery }

Future<void> chooseAndSendAndroidPhoto(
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

  _photoInProgress = true;
  try {
    final source = await showDialog<_PhotoSource>(
      context: context,
      builder: (context) => Theme(
        data: ThemeData.dark(),
        child: AlertDialog(
          backgroundColor: const Color(0xFF17202A),
          scrollable: true,
          title: Text(chinese ? '上传照片' : 'Upload photos'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text(chinese ? '拍照上传' : 'Take photo'),
                onTap: () => Navigator.of(context).pop(_PhotoSource.camera),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(chinese ? '从相册选择' : 'Choose from gallery'),
                subtitle:
                    Text(chinese ? '可选择多张图片' : 'Select one or more images'),
                onTap: () => Navigator.of(context).pop(_PhotoSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null || !context.mounted) return;

    final host = androidPhotoTargetHost(peerId);
    if (host == null) {
      show('请通过局域网或 Tailscale IP 连接电脑。',
          'Connect to the PC using its LAN or Tailscale IP.');
      return;
    }

    final gallery = source == _PhotoSource.gallery;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'uploadStarted') {
        show('正在上传…', gallery ? 'Uploading images…' : 'Uploading photo…',
            duration: const Duration(seconds: 30));
      }
    });
    final result = await _channel.invokeMapMethod<String, Object?>(
        gallery ? 'pickAndUpload' : 'captureAndUpload', {'targetHost': host});
    if (result?['cancelled'] == true) return;
    final uploaded = result?['uploaded'] as int? ?? 0;
    if (gallery && uploaded > 0) {
      final failed = result?['failed'] as int? ?? 0;
      final copied = result?['clipboard'] == true;
      final imageCount = uploaded == 1 ? '1 image' : '$uploaded images';
      final zhFailed = failed == 0 ? '' : '，$failed 张上传失败';
      final enFailed = failed == 0 ? '' : '. $failed failed';
      final zhClipboard = copied ? '，最新已复制到剪贴板' : '，未复制到剪贴板';
      final enClipboard = copied
          ? '. Latest upload copied to the PC clipboard'
          : '. Clipboard copy failed';
      show('已上传 $uploaded 张到电脑文件夹$zhFailed$zhClipboard。',
          'Uploaded $imageCount to the PC folder$enFailed$enClipboard.');
      return;
    }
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
      case 'gallery_unavailable':
        show('无法打开相册。', 'Could not open the gallery.');
        break;
      case 'busy':
        show('已有照片正在上传。', 'Another photo upload is in progress.');
        break;
      case 'invalid_photo':
        if (gallery) {
          show('无法读取所选图片。', 'Could not read the selected images.');
        } else {
          show('无法读取拍摄的照片。', 'Could not read the captured photo.');
        }
        break;
      case 'receiver_rejected':
        show('电脑接收器拒绝了上传。', 'The PC photo receiver rejected the upload.');
        break;
      default:
        show('上传失败，请确认电脑上的照片接收器已启动。',
            'Upload failed. Check that the photo receiver is running on the PC.');
    }
  } on PlatformException {
    show('无法上传照片。', 'Could not upload the photo.');
  } on MissingPluginException {
    show('此设备无法上传照片。', 'Photo upload is unavailable on this device.');
  } finally {
    _channel.setMethodCallHandler(null);
    _photoInProgress = false;
  }
}
