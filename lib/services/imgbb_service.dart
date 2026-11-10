import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../config/secrets.dart';

class ImgbbUploadResult {
  final String url;
  final String? deleteUrl;
  final String? thumbUrl;

  const ImgbbUploadResult({
    required this.url,
    this.deleteUrl,
    this.thumbUrl,
  });

  factory ImgbbUploadResult.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>? ?? {};
    final thumb = data['thumb'] as Map<String, dynamic>?;

    return ImgbbUploadResult(
      url: (data['url'] as String?) ?? '',
      deleteUrl: data['delete_url'] as String?,
      thumbUrl: (thumb?['url'] as String?) ?? (data['display_url'] as String?),
    );
  }
}

class ImgbbService {
  final http.Client _client;

  ImgbbService({http.Client? client}) : _client = client ?? http.Client();

  /// Uploads an image file to imgBB (Part 5.4).
  /// Endpoint: POST https://api.imgbb.com/1/upload
  Future<ImgbbUploadResult> uploadImage(File imageFile) async {
    if (!AppSecrets.hasImgbbApiKey) {
      throw Exception('Chưa cấu hình khóa imgBB');
    }

    if (!imageFile.existsSync()) {
      throw Exception('Tệp ảnh không tồn tại: ${imageFile.path}');
    }

    final uri = Uri.parse('https://api.imgbb.com/1/upload');
    final request = http.MultipartRequest('POST', uri);
    request.fields['key'] = AppSecrets.imgbbApiKey;

    final multipartFile = await http.MultipartFile.fromPath(
      'image',
      imageFile.path,
    );
    request.files.add(multipartFile);

    final streamedResponse = await _client.send(request).timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        throw Exception('Hết thời gian kết nối máy chủ tải ảnh (30s)');
      },
    );

    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final Map<String, dynamic> body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['success'] == true) {
        return ImgbbUploadResult.fromJson(body);
      } else {
        final error = body['error'] as Map<String, dynamic>?;
        final msg = error?['message'] ?? 'Lỗi không xác định từ imgBB';
        throw Exception('imgBB lỗi: $msg');
      }
    } else {
      throw Exception('Tải ảnh thất bại: HTTP ${response.statusCode} - ${response.body}');
    }
  }
}
