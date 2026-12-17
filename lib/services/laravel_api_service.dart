import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class LaravelLoginResponse {
  final bool success;
  final String message;
  final String? username;
  final String? role;

  const LaravelLoginResponse({
    required this.success,
    required this.message,
    this.username,
    this.role,
  });
}

class WeeklyReportItem {
  final int id;
  final String title;
  final String filePath;
  final String downloadUrl;
  final int totalLogs;
  final String? createdAt;

  const WeeklyReportItem({
    required this.id,
    required this.title,
    required this.filePath,
    required this.downloadUrl,
    required this.totalLogs,
    this.createdAt,
  });

  factory WeeklyReportItem.fromJson(Map<String, dynamic> json) {
    final rawUrl = (json['download_url'] ?? '').toString();
    // Pastikan memakai HTTPS agar aman di Android release
    final safeUrl = rawUrl.startsWith('http://smartcity.agrobizportal.com')
        ? rawUrl.replaceFirst('http://', 'https://')
        : rawUrl;

    return WeeklyReportItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? 'Laporan Mingguan').toString(),
      filePath: (json['file_path'] ?? '').toString(),
      downloadUrl: safeUrl,
      totalLogs: (json['total_logs'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at']?.toString(),
    );
  }
}

class LaravelApiService {
  static const String baseUrl = 'https://smartcity.agrobizportal.com';
  static const Duration _timeout = Duration(seconds: 8);

  /// 1. POST /api/mobile/login
  static Future<LaravelLoginResponse> login({
    required String identifier,
    required String password,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/mobile/login'),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'username': identifier,
              'password': password,
            }),
          )
          .timeout(_timeout);

      final Map<String, dynamic> body = jsonDecode(response.body);
      final bool success = response.statusCode == 200 && body['success'] == true;

      if (success) {
        final user = body['user'] as Map<String, dynamic>?;
        return LaravelLoginResponse(
          success: true,
          message: (body['message'] ?? 'Login berhasil!').toString(),
          username: user?['username']?.toString(),
          role: user?['role']?.toString(),
        );
      }

      return LaravelLoginResponse(
        success: false,
        message: (body['message'] ?? 'Username atau password salah.').toString(),
      );
    } on SocketException {
      return const LaravelLoginResponse(
        success: false,
        message: 'Tidak dapat terhubung ke server. Periksa koneksi internet.',
      );
    } catch (e) {
      debugPrint('[LaravelApiService] Login error: $e');
      return const LaravelLoginResponse(
        success: false,
        message: 'Gagal menghubungi server login. Silakan coba lagi.',
      );
    }
  }

  /// 2. GET /api/mobile/environment-history
  static Future<List<Map<String, dynamic>>> fetchEnvironmentHistory({
    int days = 7,
    int limit = 200,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/api/mobile/environment-history?days=$days&limit=$limit');
      final response = await http.get(uri, headers: const {'Accept': 'application/json'}).timeout(_timeout);

      if (response.statusCode == 200) {
        final Map<String, dynamic> body = jsonDecode(response.body);
        if (body['success'] == true && body['data'] is List) {
          return List<Map<String, dynamic>>.from(
            (body['data'] as List).whereType<Map<String, dynamic>>(),
          );
        }
      }
    } catch (e) {
      debugPrint('[LaravelApiService] fetchEnvironmentHistory error: $e');
    }
    return [];
  }

  /// 4. GET /api/mobile/reports
  static Future<List<WeeklyReportItem>> fetchWeeklyReports() async {
    try {
      final uri = Uri.parse('$baseUrl/api/mobile/reports');
      final response = await http.get(uri, headers: const {'Accept': 'application/json'}).timeout(_timeout);

      if (response.statusCode == 200) {
        final Map<String, dynamic> body = jsonDecode(response.body);
        if (body['success'] == true && body['data'] is List) {
          return (body['data'] as List)
              .whereType<Map<String, dynamic>>()
              .map(WeeklyReportItem.fromJson)
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[LaravelApiService] fetchWeeklyReports error: $e');
    }
    return [];
  }

  /// Unduh file PDF laporan mingguan ke folder Downloads perangkat
  static Future<String?> downloadReportPdf(WeeklyReportItem report) async {
    if (report.downloadUrl.isEmpty) return null;
    try {
      final response = await http.get(Uri.parse(report.downloadUrl)).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        return null;
      }

      final sanitizedTitle = report.title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final fileName = '${sanitizedTitle}_${report.id}.pdf';

      String dirPath;
      if (Platform.isAndroid) {
        dirPath = '/storage/emulated/0/Download';
        final dir = Directory(dirPath);
        if (!await dir.exists()) {
          dirPath = Directory.systemTemp.path;
        }
      } else {
        final home = Platform.environment['HOME'] ?? Directory.systemTemp.path;
        final dlDir = Directory('$home/Downloads');
        dirPath = await dlDir.exists() ? dlDir.path : Directory.systemTemp.path;
      }

      final file = File('$dirPath/$fileName');
      await file.writeAsBytes(response.bodyBytes);
      return file.path;
    } catch (e) {
      debugPrint('[LaravelApiService] downloadReportPdf error: $e');
      return null;
    }
  }
}

