import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

@immutable
class RemoteSyncFile {
  const RemoteSyncFile({
    required this.fileId,
    required this.content,
    this.modifiedTime,
    this.md5Checksum,
  });

  final String fileId;
  final String content;
  final DateTime? modifiedTime;
  final String? md5Checksum;
}

class GoogleDriveUnauthorizedException implements Exception {
  const GoogleDriveUnauthorizedException([
    this.message = 'Google Drive authorization expired.',
  ]);

  final String message;

  @override
  String toString() => message;
}

class GoogleDriveNetworkException implements Exception {
  const GoogleDriveNetworkException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

abstract interface class GoogleDriveRemoteStore {
  Future<RemoteSyncFile?> fetchSyncFile(String accessToken);
  Future<RemoteSyncFile> uploadSyncFile(
    String accessToken,
    String content, {
    String? existingFileId,
  });
}

class HttpGoogleDriveRemoteStore implements GoogleDriveRemoteStore {
  HttpGoogleDriveRemoteStore({http.Client? client})
    : _client = client ?? http.Client();

  static const String syncFileName = 'homebase-sync.json';
  static const String _filesApiBase = 'https://www.googleapis.com/drive/v3/files';
  static const String _uploadApiBase =
      'https://www.googleapis.com/upload/drive/v3/files';

  final http.Client _client;

  @override
  Future<RemoteSyncFile?> fetchSyncFile(String accessToken) async {
    final listUri = Uri.parse(_filesApiBase).replace(
      queryParameters: const <String, String>{
        'spaces': 'appDataFolder',
        'q': "name='$syncFileName' and trashed=false",
        'fields': 'files(id,name,modifiedTime,md5Checksum)',
        'pageSize': '1',
      },
    );

    final listRes = await _send(() {
      return _client.get(
        listUri,
        headers: <String, String>{
          'Authorization': 'Bearer $accessToken',
          'Accept': 'application/json',
        },
      );
    });
    _throwIfError(listRes);

    final decoded = jsonDecode(listRes.body);
    if (decoded is! Map<String, dynamic>) {
      throw const GoogleDriveNetworkException(
        'Unexpected Google Drive response format.',
      );
    }
    final files = decoded['files'];
    if (files is! List || files.isEmpty) {
      return null;
    }

    final meta = files.first as Map<String, dynamic>;
    final fileId = meta['id'] as String?;
    if (fileId == null || fileId.isEmpty) {
      return null;
    }

    final mediaUri = Uri.parse('$_filesApiBase/$fileId').replace(
      queryParameters: const <String, String>{'alt': 'media'},
    );
    final mediaRes = await _send(() {
      return _client.get(
        mediaUri,
        headers: <String, String>{'Authorization': 'Bearer $accessToken'},
      );
    });
    _throwIfError(mediaRes);

    return RemoteSyncFile(
      fileId: fileId,
      content: mediaRes.body,
      modifiedTime: _parseModifiedTime(meta['modifiedTime'] as String?),
      md5Checksum: meta['md5Checksum'] as String?,
    );
  }

  @override
  Future<RemoteSyncFile> uploadSyncFile(
    String accessToken,
    String content, {
    String? existingFileId,
  }) async {
    if (existingFileId != null && existingFileId.isNotEmpty) {
      final patchUri = Uri.parse('$_uploadApiBase/$existingFileId').replace(
        queryParameters: const <String, String>{
          'uploadType': 'media',
          'fields': 'id,modifiedTime,md5Checksum',
        },
      );
      final patchRes = await _send(() {
        return _client.patch(
          patchUri,
          headers: <String, String>{
            'Authorization': 'Bearer $accessToken',
            'Content-Type': 'application/json; charset=utf-8',
          },
          body: utf8.encode(content),
        );
      });
      if (patchRes.statusCode != 404) {
        _throwIfError(patchRes);
        return _parseUploadedFile(patchRes.body, content);
      }
    }

    final boundary = 'homebase_sync_${DateTime.now().microsecondsSinceEpoch}';
    final metadataJson = jsonEncode(<String, Object?>{
      'name': syncFileName,
      'parents': <String>['appDataFolder'],
    });
    final multipartBody =
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$metadataJson\r\n'
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$content\r\n'
        '--$boundary--';

    final createUri = Uri.parse(_uploadApiBase).replace(
      queryParameters: const <String, String>{
        'uploadType': 'multipart',
        'fields': 'id,modifiedTime,md5Checksum',
      },
    );
    final createRes = await _send(() {
      return _client.post(
        createUri,
        headers: <String, String>{
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'multipart/related; boundary=$boundary',
        },
        body: utf8.encode(multipartBody),
      );
    });
    _throwIfError(createRes);
    return _parseUploadedFile(createRes.body, content);
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(const Duration(seconds: 25));
    } catch (e) {
      throw GoogleDriveNetworkException('Network error: $e');
    }
  }

  void _throwIfError(http.Response res) {
    if (res.statusCode == 401) {
      throw const GoogleDriveUnauthorizedException();
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw GoogleDriveNetworkException(
        'Google Drive error (HTTP ${res.statusCode})',
        statusCode: res.statusCode,
      );
    }
  }

  RemoteSyncFile _parseUploadedFile(String responseBody, String content) {
    final decoded = jsonDecode(responseBody) as Map<String, dynamic>;
    final id = decoded['id'] as String? ?? '';
    return RemoteSyncFile(
      fileId: id,
      content: content,
      modifiedTime: _parseModifiedTime(decoded['modifiedTime'] as String?),
      md5Checksum: decoded['md5Checksum'] as String?,
    );
  }

  DateTime? _parseModifiedTime(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }
}

class InMemoryGoogleDriveRemoteStore implements GoogleDriveRemoteStore {
  RemoteSyncFile? _file;
  int _counter = 0;

  RemoteSyncFile? get currentFile => _file;

  @override
  Future<RemoteSyncFile?> fetchSyncFile(String accessToken) async => _file;

  @override
  Future<RemoteSyncFile> uploadSyncFile(
    String accessToken,
    String content, {
    String? existingFileId,
  }) async {
    final id = existingFileId ?? _file?.fileId ?? 'mem-file-${++_counter}';
    _file = RemoteSyncFile(
      fileId: id,
      content: content,
      modifiedTime: DateTime.now().toUtc(),
      md5Checksum: '${content.hashCode}',
    );
    return _file!;
  }

  void seedRawContent(String content, {String fileId = 'mem-file-seed'}) {
    _file = RemoteSyncFile(
      fileId: fileId,
      content: content,
      modifiedTime: DateTime.now().toUtc(),
      md5Checksum: '${content.hashCode}',
    );
  }

  void clear() {
    _file = null;
  }
}
